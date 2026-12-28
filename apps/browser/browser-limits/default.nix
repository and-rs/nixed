{
  lib,
  runCommand,
  callPackage,
  bun,
  age,
  dnsmasq,
  makeWrapper,
}:
let
  browser = callPackage ../build.nix { };
in
runCommand "browser-limits-rules" { nativeBuildInputs = [ makeWrapper ]; } ''
  mkdir -p "$out/share/browser-tools/browser/browser-limits"
  cp ${browser}/browser/browser-limits/rules.js "$out/share/browser-tools/browser/browser-limits/"
  cp ${browser}/browser/atomic-text.js "$out/share/browser-tools/browser/"
  cp -R ${browser}/browser/browser-limits/src "$out/share/browser-tools/extension"
  makeWrapper ${bun}/bin/bun "$out/bin/browser-limits-rules" \
    --add-flags "$out/share/browser-tools/browser/browser-limits/rules.js" \
    --add-flags "--encrypted ${../../../secrets/browser-limits.age} --extension-source $out/share/browser-tools/extension" \
    --prefix PATH : ${
      lib.makeBinPath [
        age
        dnsmasq
      ]
    }
''
