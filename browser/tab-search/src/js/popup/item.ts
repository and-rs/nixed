export type SearchFields = {
  title: string;
  displayURL: string;
};

export type TabItem = SearchFields & {
  kind: "tab";
  id?: number | undefined;
  windowId: number;
  url: string;
  faviconURL: string;
  lastVisit: number;
  otherWindow: boolean;
};

export type BookmarkItem = SearchFields & {
  kind: "bookmark";
  id: string;
  url: string;
  faviconURL: string;
  lastVisit?: never;
  otherWindow?: never;
};

export type PopupItem = TabItem | BookmarkItem;

export type Scored<T> = T & {
  hitMasks?: Partial<Record<keyof SearchFields, number[]>>;
  score?: number;
};
