import type { TabItem } from "../item.js";
import addURLs from "./add-urls.js";

export default async function getTabs(): Promise<TabItem[]> {
  const [tabs, [active]] = await Promise.all([
    chrome.tabs.query({}),
    chrome.tabs.query({ active: true, lastFocusedWindow: true }),
  ]);
  const popupURL = chrome.runtime.getURL("popup.html");
  return tabs
    .filter((tab) => tab.id !== active?.id && tab.url !== popupURL)
    .map((tab) =>
      addURLs({
        ...tab,
        kind: "tab" as const,
        lastVisit: tab.lastAccessed ?? 0,
        otherWindow: tab.windowId !== active?.windowId,
      }),
    )
    .sort((a, b) => b.lastVisit - a.lastVisit);
}
