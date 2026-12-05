import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { join } from "node:path";
import { test } from "node:test";
import { createContext, runInContext } from "node:vm";

const source = (name: string) =>
  readFileSync(join(import.meta.dirname, "src", "js", name), "utf8");
const redirect = {
  hosts: ["reddit.com", "www.reddit.com"],
  paths: ["/", "/r/popular"],
  to: "https://www.reddit.com/user/example/m/dev",
};
const redirects = [redirect];
const context = createContext({ URL });
runInContext(source("logic.js"), context);
const logic = context.BrowserLimits as typeof BrowserLimits;

test("redirects cover root queries and popular without catching useful pages", () => {
  for (const url of [
    "https://reddit.com/",
    "https://www.reddit.com/?feed=home",
    "https://www.reddit.com/r/popular/?geo=US",
  ]) {
    assert.equal(logic.redirect(url, redirects), redirect.to);
  }
  for (const url of [
    redirect.to,
    "https://www.reddit.com/r/programming/",
    "https://www.reddit.com.evil.example/",
  ]) {
    assert.equal(logic.redirect(url, redirects), null);
  }
});

test("direct posts and communities use canonical metadata endpoints", () => {
  assert.equal(
    logic.metadataURL(
      "https://www.reddit.com/r/example/comments/abc123/title/",
    ),
    "https://www.reddit.com/comments/abc123.json?raw_json=1&limit=1",
  );
  assert.equal(
    logic.metadataURL("https://www.reddit.com/comments/abc123/"),
    "https://www.reddit.com/comments/abc123.json?raw_json=1&limit=1",
  );
  assert.equal(
    logic.metadataURL("https://www.reddit.com/r/example/new/"),
    "https://www.reddit.com/r/example/about.json?raw_json=1",
  );
  assert.equal(
    logic.metadataURL("https://www.reddit.com/user/example/"),
    "https://www.reddit.com/user/example/about.json?raw_json=1",
  );
  assert.equal(
    logic.metadataURL("https://www.reddit.com/u/example/comments/"),
    "https://www.reddit.com/user/example/about.json?raw_json=1",
  );
  assert.equal(logic.metadataURL(redirect.to), null);
});

test("NSFW metadata supports post and community fields and rejects unknown data", () => {
  assert.equal(
    logic.nsfwMetadata([{ data: { children: [{ data: { over_18: true } }] } }]),
    true,
  );
  assert.equal(logic.nsfwMetadata({ data: { over18: false } }), false);
  assert.equal(
    logic.nsfwMetadata({ data: { subreddit: { over_18: true } } }),
    true,
  );
  assert.throws(
    () => logic.nsfwMetadata({ data: {} }),
    /Missing NSFW metadata/,
  );
  assert.throws(
    () => logic.nsfwMetadata({ data: { over18: "false" } }),
    /Missing NSFW metadata/,
  );
});

test("worker only relays top-level Reddit navigation to the content script", async () => {
  const listeners: ((details: {
    frameId: number;
    tabId: number;
    url: string;
  }) => void)[] = [];
  const messages: { tabId: number; type: string }[] = [];
  const addListener = (listener: (typeof listeners)[number]) => {
    listeners.push(listener);
  };
  const sandbox = createContext({
    URL,
    chrome: {
      webNavigation: {
        onHistoryStateUpdated: { addListener },
        onReferenceFragmentUpdated: { addListener },
      },
      tabs: {
        sendMessage: (tabId: number, message: { type: string }) => {
          messages.push({ tabId, type: message.type });
          return Promise.reject(new Error("No receiver"));
        },
      },
    },
  });
  runInContext(source("background.js"), sandbox);
  assert.equal(listeners.length, 2);
  for (const listener of listeners) {
    listener({
      frameId: 0,
      tabId: 42,
      url: "https://www.reddit.com/?feed=home",
    });
    listener({ frameId: 1, tabId: 42, url: "https://www.reddit.com/" });
    listener({
      frameId: 0,
      tabId: 42,
      url: "https://www.reddit.com.evil.example/",
    });
  }
  assert.deepEqual(messages, [
    { tabId: 42, type: "browser-limits-navigation" },
    { tabId: 42, type: "browser-limits-navigation" },
  ]);
  await flush();
});

type Removable = { remove(): void };
type Marker = Removable | { closest(): Removable };
type PageOptions = {
  url?: string;
  metadata?: unknown;
  failed?: boolean;
  gate?: boolean;
  markers?: Marker[];
  rootPresent?: boolean;
};

function page({
  url = redirect.to,
  metadata = { data: { over18: false } },
  failed = false,
  gate = false,
  markers = [],
  rootPresent = true,
}: PageOptions = {}) {
  const attributes = new Set<string>();
  const navigations: string[] = [];
  let observer: (() => void) | undefined;
  let message: ((value: { type: string }) => void) | undefined;
  const location = {
    href: url,
    replace: (target: string) => navigations.push(target),
  };
  const root = {
    toggleAttribute(name: string, present: boolean) {
      if (present) attributes.add(name);
      else attributes.delete(name);
    },
  };
  let documentElement: typeof root | null = root;
  if (!rootPresent) documentElement = null;
  const document = {
    documentElement,
    querySelector: () => {
      if (gate) return {};
      return null;
    },
    querySelectorAll: () => markers,
  };
  const sandbox = createContext({
    URL,
    document,
    location,
    AbortController,
    setTimeout,
    clearTimeout,
    browserLimitsConfig: { redirects },
    chrome: {
      runtime: {
        getURL: (name: string) => `chrome-extension://boundaries/${name}`,
        onMessage: {
          addListener: (callback: NonNullable<typeof message>) => {
            message = callback;
          },
        },
      },
    },
    fetch: async () => {
      if (failed) throw new Error("Offline");
      return { ok: true, json: async () => metadata };
    },
    MutationObserver: class {
      constructor(callback: () => void) {
        observer = callback;
      }
      // Registering the callback is enough for this mock.
      observe() {
        return undefined;
      }
    },
    requestAnimationFrame: (callback: () => void) => callback(),
    addEventListener() {
      return undefined;
    },
  });
  runInContext(source("logic.js"), sandbox);
  runInContext(source("content.js"), sandbox);
  assert.ok(observer);
  assert.ok(message);
  const notifyMutation = observer;
  const notifyMessage = message;
  return {
    attributes,
    navigations,
    location,
    mutate: notifyMutation,
    message: () => notifyMessage({ type: "browser-limits-navigation" }),
    attachRoot() {
      document.documentElement = root;
      notifyMutation();
    },
  };
}

const flush = () => new Promise<void>((resolve) => setImmediate(resolve));

test("marked cards are removed rather than blurred, including inserted cards", () => {
  let removed = 0;
  const markers: Marker[] = [];
  const current = page({ markers });
  markers.push({ closest: () => ({ remove: () => removed++ }) });
  current.mutate();
  assert.equal(removed, 1);
  assert.deepEqual(current.navigations, []);
});

test("direct NSFW community blocks without a reveal action", async () => {
  const current = page({
    url: "https://www.reddit.com/r/example/",
    metadata: { data: { over18: true } },
  });
  assert.equal(current.attributes.has("data-browser-limits-ready"), false);
  await flush();
  assert.deepEqual(current.navigations, [
    "chrome-extension://boundaries/blocked.html",
  ]);
  assert.equal(current.attributes.has("data-browser-limits-ready"), false);
});

test("verified safe community becomes visible", async () => {
  const current = page({ url: "https://www.reddit.com/r/example/" });
  await flush();
  assert.equal(current.attributes.has("data-browser-limits-ready"), true);
  assert.deepEqual(current.navigations, []);
});

test("late document roots stay hidden until verification completes", async () => {
  const current = page({
    url: "https://www.reddit.com/r/example/",
    rootPresent: false,
  });
  current.attachRoot();
  assert.equal(current.attributes.has("data-browser-limits-ready"), false);
  await flush();
  assert.equal(current.attributes.has("data-browser-limits-ready"), true);
  const feed = page({ rootPresent: false });
  feed.attachRoot();
  assert.equal(feed.attributes.has("data-browser-limits-ready"), true);
});

test("metadata failure and malformed responses fail closed", async () => {
  for (const options of [{ failed: true }, { metadata: { data: {} } }]) {
    const current = page({
      url: "https://www.reddit.com/r/example/",
      ...options,
    });
    await flush();
    assert.deepEqual(current.navigations, [
      "chrome-extension://boundaries/blocked.html",
    ]);
    assert.equal(current.attributes.has("data-browser-limits-ready"), false);
  }
});

test("Reddit age gates have no bypass", () => {
  const current = page({ gate: true });
  assert.deepEqual(current.navigations, [
    "chrome-extension://boundaries/blocked.html",
  ]);
});

test("SPA navigation redirects home and checks newly visited communities", async () => {
  const home = page();
  home.location.href = "https://www.reddit.com/?feed=home";
  home.message();
  assert.deepEqual(home.navigations, [redirect.to]);
  assert.equal(home.attributes.has("data-browser-limits-ready"), false);
  const community = page({ metadata: { data: { over18: true } } });
  community.location.href = "https://www.reddit.com/r/example/";
  community.message();
  await flush();
  assert.deepEqual(community.navigations, [
    "chrome-extension://boundaries/blocked.html",
  ]);
});

test("stale metadata cannot block a subsequent safe navigation", async () => {
  const current = page({
    url: "https://www.reddit.com/r/example/",
    metadata: { data: { over18: true } },
  });
  current.location.href = redirect.to;
  current.message();
  await flush();
  assert.deepEqual(current.navigations, []);
  assert.equal(current.attributes.has("data-browser-limits-ready"), true);
});

test("manifest exposes no action, options, or reveal controls", () => {
  const manifest = JSON.parse(
    readFileSync(join(import.meta.dirname, "src", "manifest.json"), "utf8"),
  );
  assert.equal(manifest.action, undefined);
  assert.equal(manifest.options_ui, undefined);
  assert.equal(manifest.options_page, undefined);
  assert.equal(manifest.background.service_worker, "js/background.js");
  assert.deepEqual(manifest.content_scripts[0].js, [
    "config.js",
    "js/logic.js",
    "js/content.js",
  ]);
});
