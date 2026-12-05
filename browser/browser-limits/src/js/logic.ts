const browserLimitsLogic: typeof BrowserLimits = {
  redirect(url, redirects) {
    const parsed = new URL(url);
    if (!["http:", "https:"].includes(parsed.protocol)) return null;
    const path = parsed.pathname.replace(/\/+$/, "") || "/";
    return (
      redirects.find(
        (rule) =>
          rule.hosts.includes(parsed.hostname) &&
          rule.paths.some(
            (candidate) => (candidate.replace(/\/+$/, "") || "/") === path,
          ),
      )?.to ?? null
    );
  },

  metadataURL(url) {
    const parsed = new URL(url);
    const post = parsed.pathname.match(
      /^\/(?:r\/[^/]+\/)?comments\/([a-z0-9]+)(?:\/|$)/i,
    );
    if (post)
      return `https://www.reddit.com/comments/${post[1]}.json?raw_json=1&limit=1`;
    const community = parsed.pathname.match(/^\/r\/([^/]+)(?:\/|$)/i);
    if (community?.[1])
      return `https://www.reddit.com/r/${encodeURIComponent(community[1])}/about.json?raw_json=1`;
    const profile = parsed.pathname.match(
      /^\/(?:user|u)\/([^/]+)(?:\/(?:overview|submitted|comments|posts))?\/?$/i,
    );
    if (profile?.[1])
      return `https://www.reddit.com/user/${encodeURIComponent(profile[1])}/about.json?raw_json=1`;
    return null;
  },

  nsfwMetadata(value) {
    function field(object: unknown, key: string): unknown {
      if (typeof object === "object" && object !== null) {
        return (object as Record<string, unknown>)[key];
      }
    }
    let data = field(value, "data");
    if (Array.isArray(value)) {
      const children = field(field(value[0], "data"), "children");
      if (Array.isArray(children)) data = field(children[0], "data");
    }
    const nsfw =
      field(data, "over_18") ??
      field(data, "over18") ??
      field(field(data, "subreddit"), "over_18");
    if (typeof nsfw !== "boolean") throw new Error("Missing NSFW metadata");
    return nsfw;
  },
};
Object.assign(globalThis, { BrowserLimits: browserLimitsLogic });
