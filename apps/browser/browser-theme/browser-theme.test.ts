import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import {
  mkdirSync,
  mkdtempSync,
  readFileSync,
  rmSync,
  symlinkSync,
  writeFileSync,
} from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { type TestContext, test } from "node:test";
import { configureTabSearch } from "./browser-theme.js";

const id = "mmfbflaekjfllceokohbkjafnljjgafl";
const command = "_execute_action";
type Preferences = Parameters<typeof configureTabSearch>[0];

function fixture(t: TestContext) {
  const root = mkdtempSync(join(tmpdir(), "browser-theme-"));
  t.after(() => {
    rmSync(root, { force: true, recursive: true });
  });
  const profile = join(root, "Default");
  mkdirSync(profile);
  const manifest = join(root, "manifest.json");
  function writeManifest(shortcut: string) {
    writeFileSync(
      manifest,
      JSON.stringify({
        commands: {
          [command]: { suggested_key: { default: shortcut, mac: "Command+O" } },
        },
      }),
    );
  }
  writeManifest("Ctrl+O");
  const prefs = {
    unrelated: true,
    extensions: {
      settings: {
        [id]: {
          path: "unchanged",
          commands: Object.create(null) as Record<string, unknown>,
        },
      },
      commands: {
        "linux:Alt+E": { extension: id, command_name: command },
        "linux:Alt+Q": { extension: id, command_name: "010-open-popup-window" },
        "linux:Alt+X": { extension: "other", command_name: "other" },
      },
    },
  };
  const preferences = join(profile, "Preferences");
  writeFileSync(preferences, JSON.stringify(prefs));
  const browser = join(root, "browser.js");
  writeFileSync(browser, "process.exit(17);");
  const readPrefs = () =>
    JSON.parse(readFileSync(preferences, "utf8")) as Preferences;
  const launch = (...flags: string[]) =>
    spawnSync(
      process.execPath,
      [
        "--no-warnings",
        join(import.meta.dirname, "browser-theme.js"),
        "--tab-search-manifest",
        manifest,
        ...flags,
        "launch",
        "--",
        process.execPath,
        browser,
        `--user-data-dir=${root}`,
      ],
      { env: { ...process.env, XDG_CONFIG_HOME: root }, encoding: "utf8" },
    );
  return {
    root,
    profile,
    manifest,
    prefs,
    preferences,
    readPrefs,
    writeManifest,
    launch,
  };
}

test("shortcut migration preserves unrelated entries and is idempotent on both platforms", (t) => {
  const { prefs, manifest } = fixture(t);
  for (const [platform, key] of [
    ["linux", "linux:Ctrl+O"],
    ["darwin", "mac:Command+O"],
  ] as const) {
    const input = structuredClone(prefs) as Preferences & {
      unrelated: boolean;
    };
    assert.equal(
      configureTabSearch(input, manifest, undefined, platform),
      true,
    );
    const bindings = input.extensions?.commands;
    assert.equal(bindings?.[key]?.command_name, command);
    assert.equal(bindings?.[key]?.global, false);
    if (platform === "linux")
      assert.equal(bindings?.["linux:Alt+E"], undefined);
    assert.deepEqual(
      bindings?.["linux:Alt+Q"],
      prefs.extensions.commands["linux:Alt+Q"],
    );
    assert.deepEqual(
      bindings?.["linux:Alt+X"],
      prefs.extensions.commands["linux:Alt+X"],
    );
    assert.equal(input.unrelated, true);
    assert.equal(
      input.extensions?.settings?.[id]?.commands?.[command]?.was_assigned,
      true,
    );
    const before = structuredClone(input);
    configureTabSearch(input, manifest, undefined, platform);
    assert.deepEqual(input, before);
  }
});

test("uninstalled tab search does not create preferences", (t) => {
  const { manifest } = fixture(t);
  const prefs = { unrelated: true, browser: {} };
  assert.equal(configureTabSearch(prefs, manifest), false);
  assert.deepEqual(prefs, { unrelated: true, browser: {} });
});

test("a manifest change replaces the previous assignment", (t) => {
  const { manifest, readPrefs, writeManifest } = fixture(t);
  const prefs = readPrefs();
  configureTabSearch(prefs, manifest, undefined, "linux");
  writeManifest("Ctrl+P");
  configureTabSearch(prefs, manifest, undefined, "linux");
  assert.equal(prefs.extensions?.commands?.["linux:Ctrl+O"], undefined);
  assert.equal(prefs.extensions?.commands?.["linux:Ctrl+P"]?.extension, id);
});

function platformKey() {
  if (process.platform === "darwin") return "mac:Command+O";
  return "linux:Ctrl+O";
}

test("launch assigns a shortcut without a palette and preserves the browser exit code", (t) => {
  const { launch, readPrefs } = fixture(t);
  const result = launch();
  assert.equal(result.stderr, "");
  assert.equal(result.status, 17);
  assert.equal(
    readPrefs().extensions?.commands?.[platformKey()]?.extension,
    id,
  );
});

test("launch uses a secure registration without rewriting it", (t) => {
  const { profile, preferences, prefs, launch, readPrefs } = fixture(t);
  const secure = join(profile, "Secure Preferences");
  const original = JSON.stringify({
    extensions: { settings: prefs.extensions.settings },
  });
  writeFileSync(secure, original);
  writeFileSync(
    preferences,
    JSON.stringify({ extensions: { commands: prefs.extensions.commands } }),
  );
  assert.equal(launch().status, 17);
  const updated = readPrefs();
  assert.equal(updated.extensions?.commands?.[platformKey()]?.extension, id);
  assert.equal(updated.extensions?.settings, undefined);
  assert.equal(readFileSync(secure, "utf8"), original);
});

test("launch uses the installed signed extension ID when supplied", (t) => {
  const { root, preferences, prefs, launch, readPrefs } = fixture(t);
  const signedId = "abcdefghijklmnopabcdefghijklmnop";
  const idFile = join(root, "tab-search.id");
  writeFileSync(idFile, `${signedId}\n`);
  Object.assign(prefs.extensions.settings, { [signedId]: {} });
  writeFileSync(preferences, JSON.stringify(prefs));

  assert.equal(launch("--tab-search-id-file", idFile).status, 17);
  assert.equal(
    readPrefs().extensions?.commands?.[platformKey()]?.extension,
    signedId,
  );
});

test("launch registers Helium extensions in the selected user-data directory before setting shortcuts", (t) => {
  const { root, preferences, prefs, launch, readPrefs } = fixture(t);
  const signedId = "abcdefghijklmnopabcdefghijklmnop";
  Object.assign(prefs.extensions.settings, { [signedId]: {} });
  writeFileSync(preferences, JSON.stringify(prefs));
  const installer = join(root, "install-extensions");
  writeFileSync(
    installer,
    `#!/bin/sh
mkdir -p "$1/nixed"
printf '%s\\n' '${signedId}' > "$1/nixed/tab-search.id"
`,
    { mode: 0o700 },
  );

  const result = launch("--install-extensions", installer);
  assert.equal(result.stderr, "");
  assert.equal(result.status, 17);
  assert.equal(
    readPrefs().extensions?.commands?.[platformKey()]?.extension,
    signedId,
  );
  assert.equal(
    readFileSync(
      join(root, "External Extensions", "nixed", "tab-search.id"),
      "utf8",
    ).trim(),
    signedId,
  );
});

test("a dangling Chromium lock leaves preferences untouched", (t) => {
  const { root, preferences, launch } = fixture(t);
  symlinkSync("missing-host-123", join(root, "SingletonLock"));
  const before = readFileSync(preferences, "utf8");
  assert.equal(launch().status, 17);
  assert.equal(readFileSync(preferences, "utf8"), before);
});
