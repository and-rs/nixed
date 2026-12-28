declare const BrowserLimits: {
  redirect(url: string, config: BrowserLimitsConfig): string | null;
};

type BrowserLimitsConfig = { hosts: string[]; allows: string[]; multi: string };

declare const browserLimitsConfig: BrowserLimitsConfig;
declare function importScripts(...urls: string[]): void;
