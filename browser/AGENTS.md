# Browser tooling

- Put each extension in `browser/<name>/`, with its manifest at
  `src/manifest.json`, TypeScript scripts under `src/js/`, and tests in
  `<name>.test.ts`. Organize other assets under `src/` as needed.
- Use TypeScript for browser scripts and tests; Chromium loads the compiled
  JavaScript. Keep manifest paths and tests aligned with the compiled assets.
- The shared build treats each directory here except `browser-theme` as an
  extension. It checks
  their layout, runs Biome and strict TypeScript, and runs tests with Bun.
  Run `just browser-check` to verify changes.
- Follow the rules in `biome.json` and `tsconfig.browser.json` at the repository
  root. Browser helpers such as `browser-theme` are not extensions and need not
  follow the extension layout.
