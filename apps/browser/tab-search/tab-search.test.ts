import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { existsSync, readFileSync } from "node:fs";
import { join } from "node:path";
import { type TestContext, test } from "node:test";
import { runInNewContext } from "node:vm";
import addURLs from "./src/js/popup/data/add-urls.js";
import getBookmarks from "./src/js/popup/data/get-bookmarks.js";
import getTabs from "./src/js/popup/data/init-tabs.js";
import type { Scored, SearchFields } from "./src/js/popup/item.js";
import scoreItems from "./src/js/popup/score/score-items.js";

const root = join(import.meta.dirname, "src");
const runtime = {
  getURL: (path: string) => `chrome-extension://tab-search/${path}`,
};
type MockTab = Pick<chrome.tabs.Tab, "id" | "url" | "title" | "windowId"> &
  Partial<Pick<chrome.tabs.Tab, "lastAccessed" | "discarded" | "frozen">>;
type MockBookmark = Pick<
  chrome.bookmarks.BookmarkTreeNode,
  "id" | "title" | "parentId" | "url"
> & {
  children?: MockBookmark[];
};
type MockChrome = {
  tabs?: { query(queryInfo: chrome.tabs.QueryInfo): Promise<MockTab[]> };
  bookmarks?: { getTree(): Promise<MockBookmark[]> };
};

function installChrome(t: TestContext, api: MockChrome = {}) {
  const previous = Object.getOwnPropertyDescriptor(globalThis, "chrome");
  Object.defineProperty(globalThis, "chrome", {
    configurable: true,
    value: { runtime, ...api },
  });
  t.after(() => {
    if (previous) Object.defineProperty(globalThis, "chrome", previous);
    else Reflect.deleteProperty(globalThis, "chrome");
  });
}

test("only the toolbar action and necessary permissions remain", () => {
  const manifest = JSON.parse(
    readFileSync(join(root, "manifest.json"), "utf8"),
  ) as {
    permissions: string[];
    commands: { _execute_action: { suggested_key: Record<string, string> } };
    key: string;
    action: { default_popup: string; default_icon: Record<string, string> };
    background?: unknown;
    options_ui?: unknown;
    content_scripts?: unknown;
    icons: Record<string, string>;
  };
  assert.deepEqual(manifest.permissions, ["tabs", "bookmarks", "favicon"]);
  assert.deepEqual(Object.keys(manifest.commands), ["_execute_action"]);
  assert.deepEqual(manifest.commands._execute_action.suggested_key, {
    default: "Ctrl+O",
    mac: "Command+O",
  });
  assert.ok(
    !manifest.background && !manifest.options_ui && !manifest.content_scripts,
  );
  const digest = createHash("sha256")
    .update(Buffer.from(manifest.key, "base64"))
    .digest("hex")
    .slice(0, 32);
  const id = [...digest]
    .map((char) => String.fromCharCode(97 + parseInt(char, 16)))
    .join("");
  assert.equal(
    id,
    "mmfbflaekjfllceokohbkjafnljjgafl",
    "source manifest preserves the installed extension identity",
  );
  assert.ok(existsSync(join(root, manifest.action.default_popup)));
  assert.deepEqual(manifest.action.default_icon, {
    16: manifest.icons[16],
    32: manifest.icons[32],
  });
  for (const size of [16, 32, 48, 128]) {
    const path = manifest.icons[size];
    assert.ok(path, `missing ${size}px icon from manifest`);
    assert.ok(existsSync(join(root, path)));
  }
});

test("all other open tabs survive, including unvisited, discarded and frozen tabs across windows", async (t) => {
  const active = {
    id: 1,
    windowId: 10,
    title: "Active",
    url: "https://active/",
    lastAccessed: 300,
  };
  const live: MockTab[] = [
    active,
    {
      id: 2,
      windowId: 10,
      title: "Older",
      url: "https://older/",
      lastAccessed: 100,
    },
    {
      id: 3,
      windowId: 20,
      title: "Recent",
      url: "https://recent/",
      lastAccessed: 200,
    },
    ...Array.from({ length: 15 }, (_, i) => ({
      id: i + 4,
      windowId: 20,
      url: `https://hibernated-${i}/`,
      discarded: true,
      frozen: true,
    })),
    { id: 99, windowId: 10, url: runtime.getURL("popup.html") },
  ];
  installChrome(t, {
    tabs: {
      query: async (query) => {
        if (query.active) return structuredClone([active]);
        return structuredClone(live);
      },
    },
  });
  const tabs = await getTabs();
  assert.deepEqual(
    tabs.map((tab) => tab.id),
    [3, 2, ...live.slice(3, -1).map((tab) => tab.id)],
  );
  assert.equal(tabs[0]?.otherWindow, true);
  assert.equal(tabs[1]?.otherWindow, false);
  assert.equal(
    tabs.filter(
      (tab) =>
        "discarded" in tab && tab.discarded && "frozen" in tab && tab.frozen,
    ).length,
    15,
  );
  assert.equal(scoreItems(tabs, "").length, 17);
  assert.equal(scoreItems(tabs, "hibernated").length, 15);
  live.splice(1, 1);
  assert.ok(!(await getTabs()).some((tab) => tab.id === 2));
});

test("tab query failures propagate instead of yielding stale results", async (t) => {
  const error = new Error("browser unavailable");
  installChrome(t, {
    tabs: {
      query: async () => {
        throw error;
      },
    },
  });
  await assert.rejects(getTabs(), error);
});

test("no other tabs produces an empty list, including when no active tab exists", async (t) => {
  const tabs = { query: async (): Promise<MockTab[]> => [] };
  installChrome(t, { tabs });
  assert.deepEqual(await getTabs(), []);
  const active = {
    id: 1,
    url: "https://active/",
    windowId: 1,
    lastAccessed: 0,
  };
  tabs.query = async () => [active];
  assert.deepEqual(await getTabs(), []);
});

test("pending URLs, missing titles, malformed escapes and favicon URL encoding are safe", (t) => {
  installChrome(t);
  const item = addURLs({ pendingUrl: "https://www.example/%bad?x=1&size=99" });
  assert.equal(item.url, "https://www.example/%bad?x=1&size=99");
  assert.equal(item.title, item.url);
  assert.equal(item.displayURL, "example/%bad?x=1&size=99");
  assert.equal(new URL(item.faviconURL).searchParams.get("pageUrl"), item.url);
  assert.equal(new URL(item.faviconURL).searchParams.get("size"), "32");
  assert.equal(addURLs({}).title, "Untitled tab");
});

test("bookmark search retains folder paths, deduplicates URLs and never mutates the tree", async (t) => {
  const tree: MockBookmark[] = [
    {
      id: "0",
      title: "",
      children: [
        {
          id: "1",
          parentId: "0",
          title: "Bookmarks bar",
          children: [
            {
              id: "2",
              parentId: "1",
              title: "Work",
              children: [
                { id: "3", title: "Project docs", url: "https://example/docs" },
                { id: "4", title: "Duplicate", url: "https://example/docs" },
              ],
            },
            { id: "5", title: "中文", url: "https://example/chinese" },
          ],
        },
      ],
    },
  ];
  const original = structuredClone(tree);
  const bookmarks = { getTree: async () => tree };
  installChrome(t, { bookmarks });
  const [a, b] = await Promise.all([getBookmarks(), getBookmarks()]);
  assert.equal(a.length, 2);
  assert.deepEqual(a, b);
  assert.deepEqual(tree, original);
  assert.equal(a.find((item) => item.id === "3")?.title, "Work / Project docs");
  assert.ok(a.every((item) => item.kind === "bookmark"));
  assert.equal(scoreItems(a, "work docs").length, 1);
  assert.equal(scoreItems(a, "中文").length, 1);
  bookmarks.getTree = async () => {
    throw new Error("denied");
  };
  await assert.rejects(getBookmarks(), /denied/);
});

type TestSearchItem = Scored<SearchFields & { lastVisit?: number }>;

test("upstream fuzzy matching handles multiple tokens, highlights and long queries without reordering the source", (t) => {
  installChrome(t);
  const items: TestSearchItem[] = [
    addURLs({
      title: "Project Documentation",
      url: "https://example/api",
      lastVisit: 100,
    }),
    addURLs({ title: "Unrelated", url: "https://other/", lastVisit: 200 }),
  ];
  assert.equal(scoreItems(items, "prj doc")[0]?.title, "Project Documentation");
  assert.equal(scoreItems(items, "PROJECT api").length, 1);
  assert.ok(items[0]?.hitMasks?.title?.length);
  assert.equal(items[0]?.title, "Project Documentation");
  assert.equal(scoreItems(items, "not-found-anywhere").length, 0);
  assert.equal(scoreItems(items, "  "), items);
  const long = "a sufficiently long literal phrase for matching";
  assert.equal(
    scoreItems([addURLs({ title: long, url: "https://example/" })], long)
      .length,
    1,
  );
});

test("repeated search tokens cannot reuse the same match in a field", (t) => {
  installChrome(t);
  const once = addURLs({ title: "Echo", url: "https://example/" });
  const twice: TestSearchItem = addURLs({
    title: "Echo Echo",
    url: "https://example/",
  });
  assert.deepEqual(scoreItems([once, twice], "echo echo"), [twice]);
  assert.deepEqual(twice.hitMasks?.title, [0, 1, 2, 3, 5, 6, 7, 8]);
});

test("popup refresh preserves selection by identity; removal clamps and a new query resets it", async () => {
  type Key = Partial<
    Pick<
      KeyboardEvent,
      "ctrlKey" | "metaKey" | "altKey" | "shiftKey" | "repeat" | "isComposing"
    >
  >;
  type PopupEvent = Key & { key: string; preventDefault(): void };
  class MockElement {
    children: MockElement[] = [];
    attributes: Record<string, string> = {};
    listeners: Record<string, (event?: PopupEvent) => void | Promise<void>> =
      {};
    value = "";
    classList = {
      toggle() {
        return false;
      },
    };
    append(...nodes: MockElement[]) {
      this.children.push(...nodes);
    }
    replaceChildren(fragment?: MockElement) {
      this.children = [...(fragment?.children ?? [])];
    }
    setAttribute(key: string, value: string) {
      this.attributes[key] = value;
    }
    removeAttribute(key: string) {
      delete this.attributes[key];
    }
    addEventListener(
      name: string,
      callback: (event?: PopupEvent) => void | Promise<void>,
    ) {
      this.listeners[name] = callback;
    }
    scrollIntoView() {
      return undefined;
    }
    focus() {
      return undefined;
    }
  }
  const search = new MockElement();
  const results = new MockElement();
  const status = new MockElement();
  function event() {
    let listener: (() => void | Promise<void>) | undefined;
    return {
      addListener(callback: () => void | Promise<void>) {
        listener = callback;
      },
      async dispatch() {
        assert.ok(listener);
        await listener();
      },
    };
  }
  const tab = (id: number) => ({
    id,
    kind: "tab",
    title: `Tab ${id}`,
    displayURL: "example",
    windowId: 1,
  });
  let tabs = [tab(1), tab(2), tab(3)];
  let opened: number | undefined;
  const onUpdated = event();
  const onRemoved = event();
  const browser = {
    tabs: {
      onCreated: event(),
      onUpdated,
      onRemoved,
      onAttached: event(),
      onDetached: event(),
      onActivated: event(),
      update: async (id: number) => {
        opened = id;
      },
    },
    bookmarks: Object.fromEntries(
      ["onCreated", "onChanged", "onRemoved", "onMoved"].map((name) => [
        name,
        event(),
      ]),
    ),
    windows: { update: async () => undefined },
  };
  const source = readFileSync(join(root, "js/popup/main.js"), "utf8").replace(
    /^import .*;\n/gm,
    "",
  );
  const elements: Record<string, MockElement> = {
    "#search": search,
    "#results": results,
    "#status": status,
  };
  await (runInNewContext(`${source}\nready;`, {
    chrome: browser,
    getTabs: async () => structuredClone(tabs),
    getBookmarks: async () => [],
    scoreItems: (items: typeof tabs) => items,
    window: {
      close() {
        return undefined;
      },
    },
    document: {
      querySelector: (selector: string) => elements[selector],
      createElement: () => new MockElement(),
      createTextNode: () => new MockElement(),
      createDocumentFragment: () => new MockElement(),
    },
  }) as Promise<void>);
  const key = async (key: string, modifiers: Key = {}) => {
    let prevented = false;
    const keydown = search.listeners.keydown;
    assert.ok(keydown);
    await keydown({
      key,
      ...modifiers,
      preventDefault() {
        prevented = true;
      },
    });
    return prevented;
  };
  const selectedIndex = () =>
    results.children.findIndex(
      (row) => row.attributes["aria-selected"] === "true",
    );
  assert.equal(await key("n", { ctrlKey: true }), true);
  assert.equal(selectedIndex(), 1);
  await key("n", { ctrlKey: true, repeat: true });
  await key("n", { ctrlKey: true });
  assert.equal(selectedIndex(), 2, "Ctrl-N clamps at the last result");
  assert.equal(await key("p", { ctrlKey: true }), true);
  assert.equal(selectedIndex(), 1);
  await key("p", { ctrlKey: true });
  await key("p", { ctrlKey: true });
  assert.equal(selectedIndex(), 0, "Ctrl-P clamps at the first result");
  for (const modifiers of [
    {},
    { metaKey: true },
    { ctrlKey: true, metaKey: true },
    { ctrlKey: true, altKey: true },
    { ctrlKey: true, shiftKey: true },
    { ctrlKey: true, isComposing: true },
  ]) {
    assert.equal(await key("n", modifiers), false);
    assert.equal(selectedIndex(), 0);
  }
  await key("ArrowDown");
  assert.equal(selectedIndex(), 1);
  tabs = [tab(3), tab(1), tab(2)];
  await onUpdated.dispatch();
  assert.equal(selectedIndex(), 2, "selection follows tab 2 after reordering");
  await key("Enter");
  assert.equal(opened, 2, "Enter opens the retained tab, not the first result");
  tabs = [tab(3), tab(1)];
  await onRemoved.dispatch();
  assert.equal(
    selectedIndex(),
    1,
    "removed selection clamps to the remaining last row",
  );
  search.value = "new query";
  const input = search.listeners.input;
  assert.ok(input);
  await input();
  assert.equal(selectedIndex(), 0, "typing selects the first match");
  tabs = [];
  await onRemoved.dispatch();
  assert.equal(results.children.length, 0);
  assert.equal(search.attributes["aria-activedescendant"], undefined);
  assert.equal(await key("n", { ctrlKey: true }), true);
  assert.equal(await key("p", { ctrlKey: true }), true);
  assert.equal(search.attributes["aria-activedescendant"], undefined);
});

test("search preserves literal and Unicode matching with a bounded cache", () => {
  const caches: Map<string, RegExp>[] = [];
  class TrackedMap extends Map<string, RegExp> {
    constructor(entries?: Iterable<readonly [string, RegExp]>) {
      super(entries);
      caches.push(this);
    }
  }
  const source = readFileSync(
    join(root, "js/popup/score/search.js"),
    "utf8",
  ).replace("export function search", "function search");
  const search = runInNewContext(`${source}\nsearch;`, {
    Map: TrackedMap,
  }) as typeof import("./src/js/popup/score/search.js").search;
  assert.equal(search("École", "é"), 0);
  assert.equal(search("ÉCOLE", "école"), 0);
  assert.equal(search("中文", "文"), 1);
  assert.equal(search("a.b[c]", ".b["), 1);
  assert.equal(search("aXb", ".b"), -1);
  for (let i = 0; i < 1100; i++) search(`query-${i}`, `query-${i}`);
  const cache = caches[1];
  assert.ok(cache);
  assert.equal(cache.size, 1000);
  assert.ok(!cache.has("query-0"));
  search("query-100", "query-100");
  search("another query", "another query");
  assert.ok(cache.has("query-100"), "cache hits retain recently used entries");
  assert.equal(cache.size, 1000);
});
