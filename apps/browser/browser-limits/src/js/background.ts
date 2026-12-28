importScripts("../config.js");

function notifyNavigation(details: {
  frameId: number;
  tabId: number;
  url: string;
}) {
  if (details.frameId !== 0) return;
  const url = new URL(details.url);
  if (browserLimitsConfig.hosts.includes(url.hostname)) {
    // The tab may have closed or not yet loaded its content script.
    void chrome.tabs
      .sendMessage(details.tabId, { type: "browser-limits-navigation" })
      .catch(() => undefined);
  }
}

chrome.webNavigation.onHistoryStateUpdated.addListener(notifyNavigation);
chrome.webNavigation.onReferenceFragmentUpdated.addListener(notifyNavigation);
