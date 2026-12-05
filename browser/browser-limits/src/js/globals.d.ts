declare const BrowserLimits: {
  redirect(
    url: string,
    redirects: readonly BrowserLimitsRedirect[],
  ): string | null;
  metadataURL(url: string): string | null;
  nsfwMetadata(value: unknown): boolean;
};

type BrowserLimitsRedirect = { hosts: string[]; paths: string[]; to: string };

declare const browserLimitsConfig: { redirects: BrowserLimitsRedirect[] };
