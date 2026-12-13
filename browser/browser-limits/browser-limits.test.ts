import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { join } from "node:path";
import { test } from "node:test";
import { createContext, runInContext } from "node:vm";

const source = (name: string) =>
  readFileSync(join(import.meta.dirname, "src", "js", name), "utf8");
const config = {
  hosts: ["www.reddit.com", "old.reddit.com", "sh.reddit.com"],
  allows: ["neovim", "NixOS", "C_Programming"],
  multi: "https://www.reddit.com/r/c_programming+neovim+nixos",
};
const context = createContext({ URL });
runInContext(source("logic.js"), context);
const logic = context.BrowserLimits as typeof BrowserLimits;

test("only listed subreddits, their posts, and their combos are allowed", () => {
  for (const url of [
    "https://www.reddit.com/r/neovim/",
    "https://www.reddit.com/r/NixOS",
    "https://www.reddit.com/r/c_programming/top/?t=week",
    "https://old.reddit.com/r/neovim/comments/abc123/title/",
    config.multi,
    "https://www.reddit.com/r/neovim+nixos/new/",
    "https://www.reddit.com.evil.example/r/neovim/",
    "https://example.com/r/neovim/",
  ]) {
    assert.equal(logic.redirect(url, config), null);
  }
  for (const url of [
    "https://www.reddit.com/",
    "https://www.reddit.com/r/popular/",
    "https://www.reddit.com/r/programming/",
    "https://old.reddit.com/r/neovim+programming/",
    "https://www.reddit.com/r/neovim+programminglanguages/",
    "https://www.reddit.com/user/example/m/dev",
    "https://sh.reddit.com/comments/abc123",
  ]) {
    assert.equal(logic.redirect(url, config), config.multi);
  }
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
    browserLimitsConfig: config,
    importScripts: () => undefined,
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
      url: "https://old.reddit.com/?feed=home",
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
  gate?: boolean;
  markers?: Marker[];
};

function page({
  url = "https://www.reddit.com/r/neovim/",
  gate = false,
  markers = [],
}: PageOptions = {}) {
  const navigations: string[] = [];
  let observer: (() => void) | undefined;
  let message: ((value: { type: string }) => void) | undefined;
  const location = {
    href: url,
    replace: (target: string) => navigations.push(target),
  };
  const document = {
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
    browserLimitsConfig: config,
    chrome: {
      runtime: {
        onMessage: {
          addListener: (callback: NonNullable<typeof message>) => {
            message = callback;
          },
        },
      },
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
    navigations,
    location,
    mutate: notifyMutation,
    message: () => notifyMessage({ type: "browser-limits-navigation" }),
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

test("a non-allowed Reddit page goes to the board on load", () => {
  const current = page({ url: "https://www.reddit.com/r/programming/" });
  assert.deepEqual(current.navigations, [config.multi]);
});

test("SPA navigation to a non-allowed subreddit goes to the board once", () => {
  const current = page();
  current.location.href = "https://www.reddit.com/r/programming/";
  current.message();
  assert.deepEqual(current.navigations, [config.multi]);
  current.message();
  current.mutate();
  assert.deepEqual(current.navigations, [config.multi]);
});

test("SPA navigation to the board or another allowed sub stays put", () => {
  const current = page();
  current.location.href = config.multi;
  current.message();
  current.location.href = "https://www.reddit.com/r/nixos/comments/abc/title/";
  current.message();
  assert.deepEqual(current.navigations, []);
});

test("NSFW gates have no reveal action", () => {
  const current = page({ gate: true });
  assert.deepEqual(current.navigations, [config.multi]);
});

test("manifest exposes no action, options, or reveal controls", () => {
  const manifest = JSON.parse(
    readFileSync(join(import.meta.dirname, "src", "manifest.json"), "utf8"),
  );
  assert.equal(manifest.action, undefined);
  assert.equal(manifest.options_ui, undefined);
  assert.equal(manifest.options_page, undefined);
  assert.equal(manifest.web_accessible_resources, undefined);
  assert.equal(manifest.background.service_worker, "js/background.js");
  assert.deepEqual(manifest.content_scripts[0].js, [
    "config.js",
    "js/logic.js",
    "js/content.js",
  ]);
});
