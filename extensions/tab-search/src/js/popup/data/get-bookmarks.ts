import type { BookmarkItem } from "../item.js";
import addURLs from "./add-urls.js";

export default async function getBookmarks(): Promise<BookmarkItem[]> {
  const bookmarks: BookmarkItem[] = [];
  const urls = new Set<string>();

  function visit(
    nodes: chrome.bookmarks.BookmarkTreeNode[],
    path: string[] = [],
  ) {
    for (const node of nodes) {
      if (node.url && !urls.has(node.url)) {
        urls.add(node.url);
        bookmarks.push(
          addURLs({
            ...node,
            kind: "bookmark" as const,
            title: [...path, node.title || node.url].join(" / "),
          }),
        );
      } else if (node.children) {
        const nested = node.parentId && node.parentId !== "0" && node.title;
        let nextPath = path;
        if (nested) nextPath = [...path, node.title];
        visit(node.children, nextPath);
      }
    }
  }

  visit(await chrome.bookmarks.getTree());
  return bookmarks.sort((a, b) => a.title.localeCompare(b.title));
}
