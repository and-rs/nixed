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
  blockedDomains,
  browserRules,
  deployExtension,
  dnsConfig,
  main,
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
    redirects: [
      {
        hosts: ["reddit.com", "www.reddit.com"],
        paths: ["/", "/r/popular"],
        to: "https://www.reddit.com/user/example/m/dev",
      },
    ],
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

test("browser and DNS share domain rules and SafeSearch uses IPv4 and IPv6", () => {
  const rules = validate(fixture());
  assert.deepEqual(blockedDomains(rules), [
    "blocked.example",
    "proxy.example",
    "search.example",
  ]);
  const config = dnsConfig(rules);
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

test("redirects match exact hosts and literal paths", () => {
  const pattern = browserRules(validate(fixture()))[1]?.condition.regexFilter;
  assert.ok(pattern);
  const regex = new RegExp(pattern);
  for (const url of [
    "https://reddit.com/",
    "https://www.reddit.com/?feed=home",
    "https://www.reddit.com/r/popular",
    "https://www.reddit.com/r/popular/?geo=US",
    "http://www.reddit.com/",
    "https://www.reddit.com:443/",
  ])
    assert.match(url, regex);
  for (const url of [
    "https://www.reddit.com/r/programming/",
    "https://www.reddit.com/user/example/m/dev",
    "https://www.reddit.com/r/popular/comments/123/title",
    "https://www.reddit.com.evil.example/",
    "https://evil.example/?https://reddit.com/",
  ])
    assert.doesNotMatch(url, regex);
});

test("invalid domains, retained services, redirect cycles and nonpublic addresses are rejected", () => {
  for (const host of [
    "reddit.com",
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
  const rules = fixture();
  rules.redirects = [
    { hosts: ["www.reddit.com"], paths: ["/"], to: "https://www.reddit.com/" },
  ];
  assert.throws(() => validate(rules), /must not redirect again/);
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

test("extension deployment is stable, private, and idempotent", (t) => {
  const root = temporary(t);
  const source = join(root, "source");
  const output = join(root, "extension");
  mkdirSync(source);
  writeFileSync(join(source, "manifest.json"), '{"manifest_version":3}');
  mkdirSync(join(source, "js"));
  writeFileSync(join(source, "js", "logic.js"), "// source");
  const rules = validate(fixture());
  deployExtension(rules, source, output);
  const contents = () =>
    Object.fromEntries(
      ["manifest.json", "config.js", "rules.json", "js/logic.js"].map(
        (name) => [name, readFileSync(join(output, name), "utf8")],
      ),
    );
  const before = contents();
  deployExtension(rules, source, output);
  assert.deepEqual(contents(), before);
  assert.equal(statSync(output).mode & 0o777, 0o700);
  assert.equal(statSync(join(output, "config.js")).mode & 0o777, 0o600);
  assert.equal(before["js/logic.js"], "// source");
  assert.equal(before["rules.json"], JSON.stringify(browserRules(rules)));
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
  return JSON.stringify({ Status: 0, Answer: [{ type: 1, data: "1.1.1.3" }] });
}

test("refresh preserves reviewed search engine blocks", async () => {
  const original = fixture();
  const updated = await refresh(validate(original), (url) =>
    Promise.resolve(new Response(snapshot(url))),
  );
  assert.deepEqual(
    updated.sources?.reviewed_search,
    original.sources.reviewed_search,
  );
  assert.match(dnsConfig(updated), /local=\/search\.example\/\n/);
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

test("decryption and DNS validation failures leave working files intact", async (t) => {
  const output = temporary(t);
  const manifest = join(output, "manifest.json");
  const config = join(output, "dnsmasq.conf");
  writeFileSync(manifest, "previous working extension");
  writeFileSync(config, "previous working config");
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
  await assert.rejects(
    main(["--encrypted", "/unused", "dns", "--output", config], (name) => {
      if (name === "dnsmasq") throw new Error("dnsmasq failed");
      return JSON.stringify(fixture());
    }),
    /dnsmasq failed/,
  );
  assert.equal(readFileSync(config, "utf8"), "previous working config");
});
