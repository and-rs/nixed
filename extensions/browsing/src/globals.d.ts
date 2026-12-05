declare const Browsing: {
  redirect(url: string, redirects: readonly BrowsingRedirect[]): string | null;
  metadataURL(url: string): string | null;
  nsfwMetadata(value: unknown): boolean;
};

type BrowsingRedirect = { hosts: string[]; paths: string[]; to: string };

declare const browsingConfig: { redirects: BrowsingRedirect[] };
