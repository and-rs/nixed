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
  browser = callPackage ../../extensions/build.nix { };
in
runCommand "browsing-rules" { nativeBuildInputs = [ makeWrapper ]; } ''
  mkdir -p "$out/share/browser-tools/common/browsing" "$out/share/browser-tools/extensions"
  cp ${browser}/common/browsing/rules.js "$out/share/browser-tools/common/browsing/"
  cp ${browser}/extensions/atomic-text.js "$out/share/browser-tools/extensions/"
  cp -R ${browser}/extensions/browsing/src "$out/share/browser-tools/extension"
  makeWrapper ${bun}/bin/bun "$out/bin/browsing-rules" \
    --add-flags "$out/share/browser-tools/common/browsing/rules.js" \
    --add-flags "--encrypted ${../../secrets/browsing.age} --extension-source $out/share/browser-tools/extension" \
    --prefix PATH : ${
      lib.makeBinPath [
        age
        dnsmasq
      ]
    }
''
