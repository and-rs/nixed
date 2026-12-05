{
  runCommand,
  makeWrapper,
  bun,
  callPackage,
}:
let
  tabSearch = callPackage ../tab-search { };
  browser = callPackage ../build.nix { };
in
runCommand "browser-theme" { nativeBuildInputs = [ makeWrapper ]; } ''
  mkdir -p "$out/share/browser-tools/extensions/browser-theme"
  cp ${browser}/extensions/browser-theme/browser-theme.js "$out/share/browser-tools/extensions/browser-theme/"
  cp ${browser}/extensions/atomic-text.js "$out/share/browser-tools/extensions/"
  makeWrapper ${bun}/bin/bun "$out/bin/browser-theme" \
    --add-flags "--no-warnings $out/share/browser-tools/extensions/browser-theme/browser-theme.js" \
    --add-flags "--tab-search-manifest ${tabSearch}/share/tab-search/manifest.json"
''
