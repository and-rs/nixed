export default function addURLs<
  T extends {
    url?: string | undefined;
    pendingUrl?: string | undefined;
    title?: string | undefined;
  },
>(item: T) {
  let url = item.url ?? "";
  if (url === "") url = item.pendingUrl ?? "";
  let title = item.title ?? "";
  if (title === "") title = url;
  if (title === "") title = "Untitled tab";
  let displayURL = url;
  try {
    displayURL = decodeURIComponent(url);
  } catch (_error) {
    // Malformed percent escapes must not hide an otherwise valid tab.
    displayURL = url;
  }
  return {
    ...item,
    url,
    title,
    displayURL: displayURL.replace(/^(https?:\/\/)?(www\.)?/, ""),
    faviconURL: chrome.runtime.getURL(
      `_favicon/?pageUrl=${encodeURIComponent(url)}&size=32`,
    ),
  };
}
