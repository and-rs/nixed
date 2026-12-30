import assert from "node:assert/strict";
import {
  mkdirSync,
  mkdtempSync,
  readdirSync,
  readFileSync,
  rmSync,
  statSync,
  writeFileSync,
} from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { type TestContext, test } from "node:test";
import { atomicText } from "../atomic-text.js";
import {
  adultDomains,
  blockedDomains,
  browserRules,
  deployExtension,
  dnsConfig,
  main,
  multiURL,
  refresh,
  validate,
} from "./rules.js";

function fixture() {
  return {
    blocked_domains: ["blocked.example"],
    sources: {
      proxies: { domains: ["proxy.example"] },
      reviewed_search: { domains: ["search.example"], updated: "2026-11-17" },
    },
    allowed_subreddits: ["neovim", "NixOS", "C_Programming"],
    safe_search: {
      google_domains: ["google.com", "www.google.com"],
      google_ips: ["216.239.38.120", "2001:4860:4802:32::78"],
      duckduckgo_ips: ["191.235.126.53"],
    },
  };
}

function temporary(t: TestContext) {
  const root = mkdtempSync(join(tmpdir(), "browser-rules-"));
  t.after(() => {
    rmSync(root, { force: true, recursive: true });
  });
  return root;
}

function regex(pattern: string | undefined) {
  assert.ok(pattern);
  // RE2 supports the inline (?i) flag; JavaScript uses RegExp's flags.
  return new RegExp(pattern.replace(/^\(\?i\)/, ""), "i");
}

function allowPatterns(rules: ReturnType<typeof validate>) {
  return browserRules(rules)
    .filter((rule) => rule.action.type === "allow")
    .map((rule) => regex(rule.condition.regexFilter));
}

function allowsAny(patterns: RegExp[], url: string) {
  return patterns.some((pattern) => pattern.test(url));
}

test("browser and DNS share domain rules and SafeSearch uses IPv4 and IPv6", () => {
  const rules = validate(fixture());
  assert.deepEqual(blockedDomains(rules), [
    "blocked.example",
    "proxy.example",
    "search.example",
  ]);
  const config = dnsConfig(rules, []);
  assert.match(config, /local=\/blocked\.example\/\n/);
  assert.match(config, /local=\/proxy\.example\/\n/);
  assert.match(
    config,
    /host-record=www\.google\.com,216\.239\.38\.120,2001:4860:4802:32::78\n/,
  );
  assert.match(config, /host-record=duckduckgo\.com,191\.235\.126\.53\n/);
  assert.deepEqual(
    browserRules(rules)[0]?.condition.requestDomains,
    blockedDomains(rules),
  );
});

test("the board is a sorted, account-free multireddit URL", () => {
  const rules = validate(fixture());
  assert.equal(
    multiURL(rules),
    "https://www.reddit.com/r/c_programming+neovim+nixos",
  );
  const action = browserRules(rules)[1]?.action;
  assert.ok(action?.type === "redirect");
  assert.equal(action.redirect.url, multiURL(rules));
});

test("allow rules match only allowed subreddits, their posts, and combos", () => {
  const rules = validate(fixture());
  const allow = allowPatterns(rules);
  for (const url of [
    "https://www.reddit.com/r/neovim/",
    "https://www.reddit.com/r/NixOS",
    "https://www.reddit.com/r/c_programming/top/?t=week",
    "https://old.reddit.com/r/neovim/comments/abc123/title/",
    "https://www.reddit.com/r/neovim+nixos+c_programming/new/",
    multiURL(rules),
    `${multiURL(rules)}/`,
    "https://reddit.com:443/r/neovim?feed=home",
  ])
    assert.ok(allowsAny(allow, url), url);
  for (const url of [
    "https://www.reddit.com/",
    "https://old.reddit.com/r/popular/",
    "https://www.reddit.com/r/programminglanguages/",
    "https://www.reddit.com/r/neovimevil/",
    "https://www.reddit.com/user/example/m/dev",
    "https://www.reddit.com.evil.example/r/neovim/",
    "https://evil.example/?https://www.reddit.com/r/neovim/",
  ])
    assert.ok(!allowsAny(allow, url), url);
});

test("regex filters stay small and rule IDs are unique", () => {
  const generated = browserRules(validate(fixture()));
  const ids = generated.map((rule) => rule.id);
  assert.equal(new Set(ids).size, generated.length);
  for (const rule of generated) {
    if (rule.condition.regexFilter)
      assert.ok(
        rule.condition.regexFilter.length < 256,
        rule.condition.regexFilter,
      );
  }
});

test("catch-all redirect covers every other Reddit page", () => {
  const redirect = regex(
    browserRules(validate(fixture()))[1]?.condition.regexFilter,
  );
  for (const url of [
    "https://reddit.com/",
    "https://www.reddit.com/?feed=home",
    "https://old.reddit.com/r/popular/",
    "https://www.reddit.com/user/example/m/dev",
    "http://sh.reddit.com:443/comments/abc123",
  ])
    assert.match(url, redirect);
  for (const url of [
    "https://www.reddit.com.evil.example/",
    "https://evil.example/?https://www.reddit.com/",
  ])
    assert.doesNotMatch(url, redirect);
});

test("invalid domains, subreddits and nonpublic addresses are rejected", () => {
  for (const host of [
    "reddit.com",
    "old.reddit.com",
    "instagram.com",
    "google.com",
    "duckduckgo.com",
    "com",
    "bad.example/\nserver=8.8.8.8",
    "-bad.example",
    "bad..example",
  ]) {
    const rules = fixture();
    rules.blocked_domains.push(host);
    assert.throws(() => validate(rules), /domain|retained service/i);
  }
  for (const name of ["r/bad", "bad-name", "bad name", "a".repeat(22)]) {
    const rules = fixture();
    rules.allowed_subreddits.push(name);
    assert.throws(() => validate(rules), /Invalid subreddit name/);
  }
  for (const ip of [
    "127.0.0.1",
    "100.64.0.1",
    "2001:db8::1",
    "fe80::1",
    "::ffff:127.0.0.1",
  ]) {
    const data = fixture();
    data.safe_search.duckduckgo_ips.push(ip);
    assert.throws(() => validate(data), /public IP addresses/);
  }
});

test("adult feed is validated before it reaches dnsmasq", () => {
  const domains = Array.from({ length: 1000 }, (_, i) => `adult-${i}.example`);
  assert.equal(adultDomains(domains.join("\n")).length, 1000);
  assert.throws(() => adultDomains("adult.example"), /Unexpectedly small/);
  assert.throws(
    () => adultDomains(`${domains.join("\n")}\nbad.example/\nserver=8.8.8.8`),
    /Invalid domain/,
  );
});

test("adult domains are added to the DNS config", () => {
  const config = dnsConfig(validate(fixture()), ["adult.example"]);
  assert.match(config, /local=\/adult\.example\/\n/);
});

test("the adult feed cannot block the board or SafeSearch pins", () => {
  const rules = fixture();
  rules.safe_search.google_domains.push("www.google.co.uk");
  const config = dnsConfig(validate(rules), [
    "reddit.com",
    "www.reddit.com",
    "google.com",
    "google.co.uk",
    "duckduckgo.com",
    "adult.example",
  ]);
  assert.doesNotMatch(
    config,
    /local=\/(?:(?:reddit|www\.reddit|google|duckduckgo)\.com|google\.co\.uk)\//,
  );
  assert.match(config, /local=\/adult\.example\/\n/);
  assert.match(config, /host-record=www\.google\.co\.uk,/);
});

test("extension deployment is stable, private, and idempotent", (t) => {
  const root = temporary(t);
  const source = join(root, "source");
  const output = join(root, "extension");
  mkdirSync(source);
  writeFileSync(
    join(source, "manifest.json"),
    readFileSync(join(import.meta.dirname, "src", "manifest.json")),
  );
  mkdirSync(join(source, "js"));
  writeFileSync(join(source, "js", "logic.js"), "// source");
  const icon = "icons/icon_48.png";
  const iconBytes = readFileSync(join(import.meta.dirname, "src", icon));
  mkdirSync(join(source, "icons"));
  writeFileSync(join(source, icon), iconBytes);
  const rules = validate(fixture());
  deployExtension(rules, source, output);
  const contents = () => ({
    manifest: readFileSync(join(output, "manifest.json"), "utf8"),
    config: readFileSync(join(output, "config.js"), "utf8"),
    rules: readFileSync(join(output, "rules.json"), "utf8"),
    logic: readFileSync(join(output, "js/logic.js"), "utf8"),
  });
  const before = contents();
  deployExtension(rules, source, output);
  assert.deepEqual(contents(), before);
  const manifest = JSON.parse(before.manifest);
  assert.ok(
    manifest.content_scripts[0].matches.includes("*://old.reddit.com/*"),
  );
  assert.equal(statSync(output).mode & 0o777, 0o700);
  assert.equal(statSync(join(output, "config.js")).mode & 0o777, 0o600);
  assert.equal(before.logic, "// source");
  assert.equal(manifest.icons[48], icon);
  assert.deepEqual(readFileSync(join(output, icon)), iconBytes);
  assert.equal(before.rules, JSON.stringify(browserRules(rules)));
  assert.match(before.config, /"multi":"https:\/\/www\.reddit\.com\/r\//);
});

test("atomic replacement leaves just the new file", (t) => {
  const root = temporary(t);
  const output = join(root, "config");
  atomicText(output, "old");
  atomicText(output, "new");
  assert.equal(readFileSync(output, "utf8"), "new");
  assert.deepEqual(readdirSync(root), ["config"]);
});

function snapshot(url: string) {
  if (url.includes("hagezi") && url.includes("nsfw"))
    return Array.from({ length: 1000 }, (_, i) => `adult-${i}.example`).join(
      "\n",
    );
  if (url.includes("hagezi"))
    return Array.from({ length: 100 }, (_, i) => `engine-${i}.example`).join(
      "\n",
    );
  if (url.includes("redlib"))
    return JSON.stringify({
      instances: Array.from({ length: 3 }, (_, i) => ({
        url: `https://redlib-${i}.example`,
      })),
    });
  if (url.includes("supported_domains")) {
    return Array.from(
      { length: 100 },
      (_, i) =>
        `google.${String.fromCharCode(97 + Math.floor(i / 26), 97 + (i % 26))}`,
    ).join("\n");
  }
  return JSON.stringify({ Status: 0, Answer: [{ type: 1, data: "1.1.1.1" }] });
}

test("refresh preserves reviewed search engine blocks and allowlist", async () => {
  const original = fixture();
  const updated = await refresh(validate(original), (url) =>
    Promise.resolve(new Response(snapshot(url))),
  );
  assert.deepEqual(
    updated.sources?.reviewed_search,
    original.sources.reviewed_search,
  );
  assert.deepEqual(updated.allowed_subreddits, original.allowed_subreddits);
  assert.match(dnsConfig(updated, []), /local=\/search\.example\/\n/);
  assert.ok(
    browserRules(updated)[0]?.condition.requestDomains?.includes(
      "search.example",
    ),
  );
});

test("late refresh failure keeps the old ciphertext", async (t) => {
  const encrypted = join(temporary(t), "browser-limits.age");
  writeFileSync(encrypted, "previous encrypted rules");
  const commands: string[] = [];
  const downloads: string[] = [];
  await assert.rejects(
    main(
      ["--encrypted", encrypted, "refresh", "--recipient", "recipient"],
      (name) => {
        commands.push(name);
        return JSON.stringify(fixture());
      },
      (url) => {
        downloads.push(url);
        if (url.includes("supported_domains"))
          return Promise.reject(new Error("Google domain download failed"));
        return Promise.resolve(new Response(snapshot(url)));
      },
    ),
    /Google domain download failed/,
  );
  assert.equal(downloads.length, 3);
  assert.deepEqual(commands, ["age"]);
  assert.equal(readFileSync(encrypted, "utf8"), "previous encrypted rules");
});

test("failed downloads and validation keep the working DNS config and cache", async (t) => {
  const config = join(temporary(t), "dnsmasq.conf");
  const cache = `${config}.adult-domains`;
  const args = ["--encrypted", "/unused", "dns-refresh", "--output", config];
  writeFileSync(config, "previous working config");
  writeFileSync(cache, "previous cached feed");
  await assert.rejects(
    main(
      args,
      () => JSON.stringify(fixture()),
      () => Promise.reject(new Error("Adult feed download failed")),
    ),
    /Adult feed download failed/,
  );
  await assert.rejects(
    main(
      args,
      (name) => {
        if (name === "dnsmasq") throw new Error("dnsmasq failed");
        return JSON.stringify(fixture());
      },
      (url) => Promise.resolve(new Response(snapshot(url))),
    ),
    /dnsmasq failed/,
  );
  assert.equal(readFileSync(config, "utf8"), "previous working config");
  assert.equal(readFileSync(cache, "utf8"), "previous cached feed");
});

test("an offline upgrade keeps the legacy config until a feed is cached", async (t) => {
  const config = join(temporary(t), "dnsmasq.conf");
  const legacy =
    "# Generated from encrypted browser limits rules; do not edit.\nlocal=/adult.example/\n";
  writeFileSync(config, legacy);
  await main(
    ["--encrypted", "/unused", "dns", "--output", config],
    () => JSON.stringify(fixture()),
    () => assert.fail("DNS startup must not fetch"),
  );
  assert.equal(readFileSync(config, "utf8"), legacy);
});

test("first boot without the adult feed still writes a usable config", async (t) => {
  const output = join(temporary(t), "dnsmasq.conf");
  await main(
    ["--encrypted", "/unused", "dns", "--output", output],
    () => JSON.stringify(fixture()),
    () => assert.fail("DNS startup must not fetch"),
  );
  const text = readFileSync(output, "utf8");
  assert.match(text, /local=\/blocked\.example\/\n/);
  assert.match(text, /host-record=www\.google\.com,/);
  assert.doesNotMatch(text, /adult-\d+\.example/);
});

test("DNS refresh requests a restart only when rules differ", async (t) => {
  const output = join(temporary(t), "dnsmasq.conf");
  const rules = fixture();
  const run = () => JSON.stringify(rules);
  const args = ["--encrypted", "/unused", "--output", output];
  const fetchFeed = (url: string) =>
    Promise.resolve(new Response(snapshot(url)));
  const apply = () =>
    main([...args, "dns"], run, () =>
      assert.fail("DNS startup must not fetch"),
    );

  await apply();
  assert.equal(await main([...args, "dns-refresh"], run, fetchFeed), "changed");
  assert.doesNotMatch(readFileSync(output, "utf8"), /adult-0\.example/);

  rules.blocked_domains.push("new-local-block.example");
  await apply();
  const text = readFileSync(output, "utf8");
  assert.match(text, /local=\/adult-0\.example\/\n/);
  assert.match(text, /local=\/new-local-block\.example\/\n/);
  assert.equal(await main([...args, "dns-refresh"], run, fetchFeed), undefined);
});

test("decryption failure leaves the deployed extension intact", async (t) => {
  const output = temporary(t);
  const manifest = join(output, "manifest.json");
  writeFileSync(manifest, "previous working extension");
  await assert.rejects(
    main(
      [
        "--encrypted",
        "/unused",
        "extension",
        "--extension-source",
        "/unused",
        "--output",
        output,
      ],
      () => {
        throw new Error("age failed");
      },
    ),
    /age failed/,
  );
  assert.equal(readFileSync(manifest, "utf8"), "previous working extension");
});
