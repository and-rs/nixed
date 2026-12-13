const browserLimitsLogic: typeof BrowserLimits = {
  redirect(url, config) {
    const parsed = new URL(url);
    if (!["http:", "https:"].includes(parsed.protocol)) return null;
    if (!config.hosts.includes(parsed.hostname)) return null;
    const name = parsed.pathname.match(/^\/r\/([^/?#]+)/)?.[1];
    if (!name) return config.multi;
    const allows = new Set(config.allows.map((item) => item.toLowerCase()));
    if (name.split("+").every((item) => allows.has(item.toLowerCase())))
      return null;
    return config.multi;
  },
};
Object.assign(globalThis, { BrowserLimits: browserLimitsLogic });
