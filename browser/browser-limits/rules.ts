import { execFileSync } from "node:child_process";
import { mkdirSync, readdirSync, readFileSync } from "node:fs";
import { BlockList, isIP } from "node:net";
import { homedir } from "node:os";
import { join } from "node:path";
import { parseArgs } from "node:util";
import { atomicText } from "../atomic-text.js";

type Snapshot = { domains: string[]; url?: string; updated?: string };
type SafeSearch = {
  google_domains: string[];
  google_ips: string[];
  duckduckgo_ips: string[];
  updated?: string;
};
type Rules = {
  blocked_domains: string[];
  sources?: Record<string, Snapshot>;
  redirects: BrowserLimitsRedirect[];
  safe_search: SafeSearch;
};

function record(value: unknown): Record<string, unknown> {
  if (!value || typeof value !== "object" || Array.isArray(value))
    throw new Error("Expected an object in browser limits rules");
  return value as Record<string, unknown>;
}

function strings(value: unknown): value is string[] {
  return (
    Array.isArray(value) && value.every((item) => typeof item === "string")
  );
}

function domain(host: string) {
  if (
    host.length > 253 ||
    !host.includes(".") ||
    !/^[a-z0-9](?:[a-z0-9.-]*[a-z0-9])?$/.test(host) ||
    host
      .split(".")
      .some(
        (label) =>
          !label ||
          label.length > 63 ||
          label.startsWith("-") ||
          label.endsWith("-"),
      )
  )
    throw new Error("Invalid domain");
}

function sorted(values: string[]) {
  return [...new Set(values)].sort();
}

export function blockedDomains(rules: Rules) {
  return sorted([
    ...rules.blocked_domains,
    ...Object.values(rules.sources ?? {}).flatMap((source) => source.domains),
  ]);
}

function under(host: string, blocked: string[]) {
  return blocked.some((item) => host === item || host.endsWith(`.${item}`));
}

const nonPublic = new BlockList();
for (const [network, size] of [
  ["0.0.0.0", 8],
  ["10.0.0.0", 8],
  ["100.64.0.0", 10],
  ["127.0.0.0", 8],
  ["169.254.0.0", 16],
  ["172.16.0.0", 12],
  ["192.0.0.0", 24],
  ["192.0.2.0", 24],
  ["192.168.0.0", 16],
  ["198.18.0.0", 15],
  ["198.51.100.0", 24],
  ["203.0.113.0", 24],
  ["224.0.0.0", 3],
] as const)
  nonPublic.addSubnet(network, size);
for (const [network, size] of [
  ["2001::", 23],
  ["2001:db8::", 32],
  ["2002::", 16],
  ["3fff::", 20],
] as const)
  nonPublic.addSubnet(network, size, "ipv6");
const globalUnicast = new BlockList();
globalUnicast.addSubnet("2000::", 3, "ipv6");

function publicIP(ip: string) {
  const version = isIP(ip);
  if (version === 4) {
    return ip === "192.0.0.9" || ip === "192.0.0.10" || !nonPublic.check(ip);
  }
  return (
    version === 6 &&
    !ip.includes("%") &&
    globalUnicast.check(ip, "ipv6") &&
    !nonPublic.check(ip, "ipv6")
  );
}

function normalizePath(path: string) {
  return path.replace(/\/+$/, "");
}

export function validate(value: unknown): Rules {
  const rules = record(value);
  if (!strings(rules.blocked_domains) || !Array.isArray(rules.redirects))
    throw new Error("Invalid browser limits rules");
  if (rules.sources !== undefined) {
    for (const source of Object.values(record(rules.sources))) {
      if (!strings(record(source).domains))
        throw new Error("Invalid browser limits source domains");
    }
  }
  const safe = record(rules.safe_search);
  if (
    !strings(safe.google_domains) ||
    !strings(safe.google_ips) ||
    !strings(safe.duckduckgo_ips)
  ) {
    throw new Error("Invalid SafeSearch rules");
  }
  for (const entry of rules.redirects) {
    const redirect = record(entry);
    if (
      !strings(redirect.hosts) ||
      !strings(redirect.paths) ||
      typeof redirect.to !== "string"
    ) {
      throw new Error("Invalid redirect rules");
    }
  }
  // Keep metadata on reviewed sources and fields used by older snapshots.
  const validated = rules as unknown as Rules;
  const blocked = blockedDomains(validated);
  if (!blocked.length)
    throw new Error("A nonempty blocked_domains list is required");
  if (blocked.length > 20000)
    throw new Error("Unexpectedly large blocklist; review the sources");
  blocked.forEach(domain);
  for (const host of [
    "reddit.com",
    "www.reddit.com",
    "instagram.com",
    "google.com",
    "duckduckgo.com",
  ]) {
    if (under(host, blocked)) throw new Error("A retained service is blocked");
  }
  for (const redirect of validated.redirects) {
    if (!redirect.hosts.length || !redirect.paths.length)
      throw new Error("Empty redirect");
    for (const host of redirect.hosts) {
      domain(host);
      if (under(host, blocked)) throw new Error("A redirect source is blocked");
    }
    for (const path of redirect.paths) {
      if (!/^\/[a-zA-Z0-9/_-]*$/.test(path))
        throw new Error("Redirect paths must be literal paths");
    }
    const target = new URL(redirect.to);
    if (target.protocol !== "https:" || target.username || target.password) {
      throw new Error("Redirect destinations must be HTTPS URLs");
    }
    domain(target.hostname);
    if (under(target.hostname, blocked))
      throw new Error("A redirect destination is blocked");
    for (const other of validated.redirects) {
      if (
        other.hosts.includes(target.hostname) &&
        other.paths.map(normalizePath).includes(normalizePath(target.pathname))
      ) {
        throw new Error("Redirect destinations must not redirect again");
      }
    }
  }
  for (const host of safe.google_domains) {
    domain(host);
    if (!/^(?:(?:www|images|encrypted)\.)?google\.[a-z.]+$/.test(host))
      throw new Error("Unexpected Google SafeSearch hostname");
    if (under(host, blocked))
      throw new Error("A SafeSearch hostname is blocked");
  }
  for (const ips of [safe.google_ips, safe.duckduckgo_ips]) {
    if (!ips.some((ip) => isIP(ip) === 4))
      throw new Error("SafeSearch needs IPv4 addresses");
    if (!ips.every(publicIP))
      throw new Error("SafeSearch requires public IP addresses");
  }
  return validated;
}

export function dnsConfig(rules: Rules) {
  const lines = [
    "# Generated from encrypted browser limits rules; do not edit.",
  ];
  // Empty addresses return NXDOMAIN for subdomains and AAAA queries too.
  lines.push(...blockedDomains(rules).map((host) => `local=/${host}/`));
  const safe = rules.safe_search;
  for (const host of safe.google_domains)
    lines.push(`host-record=${host},${safe.google_ips.join(",")}`);
  for (const host of [
    "duckduckgo.com",
    "www.duckduckgo.com",
    "html.duckduckgo.com",
    "lite.duckduckgo.com",
    "start.duckduckgo.com",
    "safe.duckduckgo.com",
  ])
    lines.push(`host-record=${host},${safe.duckduckgo_ips.join(",")}`);
  return `${lines.join("\n")}\n`;
}

export function browserRules(rules: Rules) {
  return [
    {
      id: 1,
      priority: 1,
      action: { type: "block" },
      condition: {
        requestDomains: blockedDomains(rules),
        resourceTypes: ["main_frame", "sub_frame"],
      },
    },
    ...rules.redirects.map((redirect, index) => {
      // Validation already restricts hostnames and literal paths.
      const hosts = redirect.hosts
        .map((host) => host.replaceAll(".", "\\."))
        .join("|");
      const paths = redirect.paths
        .map((path) => {
          const literal = normalizePath(path);
          if (literal) return `${literal}/?`;
          return "/";
        })
        .join("|");
      return {
        id: index + 2,
        priority: 2,
        action: { type: "redirect", redirect: { url: redirect.to } },
        condition: {
          regexFilter: `^https?://(${hosts})(:[0-9]+)?(${paths})([?#].*)?$`,
          resourceTypes: ["main_frame"],
        },
      };
    }),
  ] as const;
}

export function deployExtension(rules: Rules, source: string, output: string) {
  // Keep the deployment path stable so Chromium keeps the extension identity.
  const manifest = readFileSync(join(source, "manifest.json"));
  mkdirSync(output, { recursive: true, mode: 0o700 });
  function copyAssets(directory: string) {
    for (const entry of readdirSync(join(source, directory), {
      withFileTypes: true,
    })) {
      const name = join(directory, entry.name);
      if (name === "manifest.json") continue;
      if (entry.isDirectory()) copyAssets(name);
      else if (entry.isFile())
        atomicText(join(output, name), readFileSync(join(source, name)));
      else throw new Error(`Unsupported extension asset: ${name}`);
    }
  }
  copyAssets("");
  atomicText(join(output, "rules.json"), JSON.stringify(browserRules(rules)));
  atomicText(
    join(output, "config.js"),
    `globalThis.browserLimitsConfig = ${JSON.stringify({ redirects: rules.redirects })};\n`,
  );
  // Publish the manifest after its scripts and generated rules are available.
  atomicText(join(output, "manifest.json"), manifest);
}

const searchSource =
  "https://raw.githubusercontent.com/hagezi/dns-blocklists/main/wildcard/nosafesearch-onlydomains.txt";
const redlibSource =
  "https://raw.githubusercontent.com/redlib-org/redlib-instances/main/instances.json";
const googleSource = "https://www.google.com/supported_domains";
type RequestSource = (url: string, init: RequestInit) => Promise<Response>;

async function download(
  request: RequestSource,
  url: string,
  headers: Record<string, string>,
) {
  const result = await request(url, {
    headers,
    signal: AbortSignal.timeout(30_000),
  });
  if (!result.ok) throw new Error(`Download failed (${result.status}): ${url}`);
  return result.text();
}

async function safeAddresses(request: RequestSource, host: string) {
  const result: string[] = [];
  for (const [type, code] of [
    ["A", 1],
    ["AAAA", 28],
  ] as const) {
    const response = await download(
      request,
      `https://cloudflare-dns.com/dns-query?name=${host}&type=${type}`,
      { Accept: "application/dns-json" },
    );
    const answer = record(JSON.parse(response));
    if (answer.Status !== 0) throw new Error("SafeSearch DNS lookup failed");
    if (Array.isArray(answer.Answer)) {
      for (const entry of answer.Answer) {
        const item = record(entry);
        if (item.type === code && typeof item.data === "string")
          result.push(item.data);
      }
    }
  }
  return result;
}

export async function refresh(rules: Rules, request: RequestSource) {
  // Fetch snapshots only through the explicit refresh command.
  const updated = new Date().toISOString().slice(0, 10);
  const headers = { "User-Agent": "browser-limits-rules/1.0" };
  const engines = (await download(request, searchSource, headers))
    .split(/\r?\n/)
    .map((line) => line.trim())
    .filter((line) => line && !line.startsWith("#"));
  const { instances } = record(
    JSON.parse(await download(request, redlibSource, headers)),
  );
  if (!Array.isArray(instances)) throw new Error("Invalid Redlib source");
  const redlib = instances.flatMap((entry: unknown) => {
    const { url } = record(entry);
    if (typeof url === "string" && url) return [new URL(url).hostname];
    return [];
  });
  if (engines.length < 100 || redlib.length < 3)
    throw new Error("Unexpectedly small source snapshot");
  const google = (await download(request, googleSource, headers))
    .split(/\r?\n/)
    .map((line) => line.trim().replace(/^\.+/, ""))
    .filter(Boolean);
  if (google.length < 100) throw new Error("Unexpected Google domain list");
  return validate({
    ...rules,
    sources: {
      ...rules.sources,
      unsupported_search: {
        url: searchSource,
        updated,
        domains: sorted(engines),
      },
      redlib: { url: redlibSource, updated, domains: sorted(redlib) },
    },
    safe_search: {
      updated,
      google_domains: sorted([
        ...google.flatMap((host) => [host, `www.${host}`, `images.${host}`]),
        "encrypted.google.com",
      ]),
      google_ips: await safeAddresses(request, "forcesafesearch.google.com"),
      duckduckgo_ips: await safeAddresses(request, "safe.duckduckgo.com"),
    },
  });
}

function runCommand(name: string, args: string[], input?: string) {
  return execFileSync(name, args, {
    encoding: "utf8",
    input: input ?? "",
    stdio: ["pipe", "pipe", "inherit"],
    maxBuffer: 64 * 1024 * 1024,
  });
}

export async function main(
  args: string[],
  run = runCommand,
  request: RequestSource = fetch,
) {
  const { values, positionals } = parseArgs({
    args,
    allowPositionals: true,
    options: {
      encrypted: { type: "string" },
      "extension-source": { type: "string" },
      identity: { type: "string" },
      output: { type: "string" },
      recipient: { type: "string", multiple: true, default: [] },
      help: { type: "boolean", short: "h" },
    },
  });
  if (values.help) {
    console.log(
      "Usage: browser-limits-rules --encrypted PATH --extension-source PATH dns|extension|refresh [--identity PATH] [--output PATH] [--recipient KEY]",
    );
    return;
  }
  const [mode] = positionals;
  const encrypted = values.encrypted;
  if (
    !encrypted ||
    positionals.length !== 1 ||
    (mode !== "dns" && mode !== "extension" && mode !== "refresh")
  ) {
    throw new Error(
      "Expected --encrypted and one of: dns, extension, refresh.",
    );
  }
  const darwin = process.platform === "darwin";
  let identityName = "agenix";
  if (darwin) identityName = "agenix-darwin";
  const identity = values.identity ?? join(homedir(), ".ssh", identityName);
  const decrypt = ["--decrypt", "--identity", identity];
  const rules = validate(JSON.parse(run("age", [...decrypt, encrypted])));
  if (mode === "refresh") {
    if (!values.recipient.length)
      throw new Error("refresh requires encryption recipients");
    const updated = await refresh(rules, request);
    const recipients = values.recipient.flatMap((key) => ["--recipient", key]);
    const ciphertext = run(
      "age",
      ["--encrypt", "--armor", ...recipients],
      `${JSON.stringify(updated, null, 2)}\n`,
    );
    // Verify this device can decrypt the new ciphertext before replacing it.
    run("age", decrypt, ciphertext);
    atomicText(encrypted, ciphertext);
  } else if (mode === "dns") {
    if (!values.output) throw new Error("dns requires --output");
    const text = dnsConfig(rules);
    run("dnsmasq", ["--test", "--conf-file=-"], text);
    atomicText(values.output, text);
  } else {
    const source = values["extension-source"];
    if (!source) throw new Error("extension requires --extension-source");
    let root = process.env.XDG_DATA_HOME ?? join(homedir(), ".local/share");
    if (darwin) root = join(homedir(), "Library/Application Support");
    const output = values.output ?? join(root, "browser-limits/extension");
    deployExtension(rules, source, output);
    console.log(output);
  }
}

if (import.meta.main) {
  try {
    await main(process.argv.slice(2));
  } catch (error) {
    let message = String(error);
    if (error instanceof Error) message = error.message;
    console.error(`browser-limits-rules: ${message}`);
    process.exitCode = 1;
  }
}
