import getBookmarks from "./data/get-bookmarks.js";
import getTabs from "./data/init-tabs.js";
import type { BookmarkItem, PopupItem, Scored, TabItem } from "./item.js";
import scoreItems from "./score/score-items.js";

const search = requiredElement<HTMLInputElement>("#search");
const list = requiredElement("#results");
const status = requiredElement("#status");
let tabs: TabItem[] = [];
let bookmarksPromise: Promise<BookmarkItem[]> | undefined;
let matches: Scored<PopupItem>[] = [];
let selected = 0;
let opening = false;
let renderVersion = 0;
let refreshVersion = 0;
let pendingResults: Promise<void> | undefined;
let renderedQuery: string | undefined;

function requiredElement<T extends HTMLElement>(selector: string): T {
  const element = document.querySelector<T>(selector);
  if (!element) throw new Error(`Missing popup element: ${selector}`);
  return element;
}

function errorMessage(error: unknown) {
  if (error instanceof Error) return error.message;
  return String(error);
}

function highlight(element: HTMLElement, text: string, indexes: number[] = []) {
  const hits = new Set(indexes);
  for (let start = 0; start < text.length; ) {
    let end = start + 1;
    while (end < text.length && hits.has(end) === hits.has(start)) end++;
    let node: Node = document.createTextNode("");
    if (hits.has(start)) node = document.createElement("b");
    node.textContent = text.slice(start, end);
    element.append(node);
    start = end;
  }
}

function select(index: number) {
  selected = Math.max(0, Math.min(index, matches.length - 1));
  for (const [i, row] of Array.from(list.children).entries()) {
    row.classList.toggle("selected", i === selected);
    row.setAttribute("aria-selected", String(i === selected));
  }
  const row = list.children[selected];
  if (row) {
    search.setAttribute("aria-activedescendant", row.id);
    row.scrollIntoView({ block: "nearest" });
  } else {
    search.removeAttribute("aria-activedescendant");
  }
}

async function updateResults() {
  const version = ++renderVersion;
  const bookmarkMode = /^\/b(?:\s|$)/i.test(search.value);
  let query = search.value;
  if (bookmarkMode) query = query.slice(2).trimStart();
  try {
    let items: PopupItem[] = tabs;
    if (bookmarkMode) {
      bookmarksPromise ??= getBookmarks();
      items = await bookmarksPromise;
    }
    if (version !== renderVersion) return;
    let previous: PopupItem | undefined;
    let previousIndex = 0;
    if (search.value === renderedQuery) {
      previous = matches[selected];
      if (previous) previousIndex = selected;
    }
    renderedQuery = search.value;
    matches = scoreItems(items, query);
    const fragment = document.createDocumentFragment();
    for (const [index, item] of matches.entries()) {
      const row = document.createElement("div");
      row.id = `result-${index}`;
      row.className = `results-list-item ${item.kind}`;
      row.setAttribute("role", "option");
      const icon = document.createElement("img");
      icon.className = "favicon";
      icon.alt = "";
      icon.src = item.faviconURL;
      icon.addEventListener(
        "error",
        () => {
          icon.src = "img/default-favicon.svg";
        },
        { once: true },
      );
      const text = document.createElement("div");
      for (const [key, className] of [
        ["title", "title"],
        ["displayURL", "url"],
      ] as const) {
        const line = document.createElement("div");
        line.className = className;
        line.title = item[key];
        let indexes: number[] | undefined;
        if (query.trim()) indexes = item.hitMasks?.[key];
        highlight(line, item[key], indexes);
        text.append(line);
      }
      const badge = document.createElement("span");
      badge.className = "badge";
      if (item.otherWindow) badge.textContent = "Other window";
      row.append(icon, text, badge);
      row.addEventListener("mousedown", (event) => event.preventDefault());
      row.addEventListener("mousemove", () => select(index));
      row.addEventListener("click", (event) => {
        void openItem(item, event);
      });
      fragment.append(row);
    }
    list.replaceChildren(fragment);
    if (previous) {
      const { kind, id } = previous;
      const retained = matches.findIndex(
        (item) => item.kind === kind && item.id === id,
      );
      if (retained >= 0) previousIndex = retained;
    }
    select(previousIndex);
    let label = "tabs";
    if (bookmarkMode) label = "bookmarks";
    if (matches.length) status.textContent = `${matches.length} ${label}`;
    else if (bookmarkMode) status.textContent = "No matching bookmarks";
    else status.textContent = "No other matching open tabs";
  } catch (error) {
    if (version !== renderVersion) return;
    bookmarksPromise = undefined;
    matches = [];
    list.replaceChildren();
    status.textContent = `Could not load results: ${errorMessage(error)}`;
  }
}

async function refreshTabs() {
  const version = ++refreshVersion;
  try {
    const fresh = await getTabs();
    if (version !== refreshVersion) return;
    tabs = fresh;
    pendingResults = updateResults();
    await pendingResults;
  } catch (error) {
    if (version === refreshVersion)
      status.textContent = `Could not load tabs: ${errorMessage(error)}`;
  }
}

async function openItem(
  item: PopupItem | undefined,
  event: Pick<KeyboardEvent, "ctrlKey" | "metaKey">,
) {
  if (!item || opening) return;
  opening = true;
  try {
    if (item.kind === "tab") {
      // Dispatch both before either can dismiss the toolbar popup.
      await Promise.all([
        updateTab(item.id, { active: true }),
        chrome.windows.update(item.windowId, { focused: true }),
      ]);
    } else if (event.ctrlKey || event.metaKey) {
      await chrome.tabs.create({ url: item.url });
    } else {
      const [active] = await chrome.tabs.query({
        active: true,
        lastFocusedWindow: true,
      });
      if (active) await updateTab(active.id, { url: item.url });
      else await chrome.tabs.create({ url: item.url });
    }
    window.close();
  } catch (error) {
    opening = false;
    await refreshTabs();
    status.textContent = `Could not open result: ${errorMessage(error)}`;
  }
}

function updateTab(
  id: number | undefined,
  properties: chrome.tabs.UpdateProperties,
) {
  if (id === undefined) return chrome.tabs.update(properties);
  return chrome.tabs.update(id, properties);
}

search.addEventListener("input", () => {
  pendingResults = updateResults();
});
search.addEventListener("keydown", async (event) => {
  if (event.isComposing) return;
  if (event.key === "Escape") {
    event.preventDefault();
    if (search.value) {
      search.value = "";
      pendingResults = updateResults();
    } else window.close();
  } else if (event.key === "Enter") {
    event.preventDefault();
    await ready;
    await pendingResults;
    await openItem(matches[selected], event);
  } else if (
    event.ctrlKey &&
    !event.altKey &&
    !event.metaKey &&
    !event.shiftKey &&
    ["n", "p"].includes(event.key.toLowerCase())
  ) {
    event.preventDefault();
    let step = -1;
    if (event.key.toLowerCase() === "n") step = 1;
    select(selected + step);
  } else if (
    ["ArrowDown", "ArrowUp", "PageDown", "PageUp"].includes(event.key)
  ) {
    event.preventDefault();
    let step = 1;
    if (event.key.startsWith("Page")) step = 10;
    if (event.key.endsWith("Up")) step = -step;
    select(selected + step);
  }
});

for (const event of [
  chrome.tabs.onCreated,
  chrome.tabs.onUpdated,
  chrome.tabs.onRemoved,
  chrome.tabs.onAttached,
  chrome.tabs.onDetached,
  chrome.tabs.onActivated,
]) {
  event.addListener(refreshTabs);
}
for (const event of [
  chrome.bookmarks.onCreated,
  chrome.bookmarks.onChanged,
  chrome.bookmarks.onRemoved,
  chrome.bookmarks.onMoved,
]) {
  event.addListener(() => {
    bookmarksPromise = undefined;
    pendingResults = updateResults();
  });
}
const ready = refreshTabs();
search.focus();
