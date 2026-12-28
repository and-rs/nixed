{ pkgs, helium }:
let
  original = "${helium}/Applications/Helium.app";
  launcher = pkgs.callPackage ../helium-launch.nix {
    browser = "${original}/Contents/MacOS/Helium";
  };
in
pkgs.runCommand "helium-themed" { } ''
  app="$out/Applications/Helium.app"
  mkdir -p "$app/Contents/MacOS"
  ln -s ${original}/Contents/Resources "$app/Contents/Resources"
  ${pkgs.libplist}/bin/plistutil -i ${original}/Contents/Info.plist -f xml \
    | ${pkgs.xmlstarlet}/bin/xmlstarlet ed \
      -u '/plist/dict/key[.="CFBundleExecutable"]/following-sibling::*[1][self::string]' \
      -v browser-theme > "$app/Contents/Info.plist"
  test "$(${pkgs.xmlstarlet}/bin/xmlstarlet sel -t -v '/plist/dict/key[.="CFBundleExecutable"]/following-sibling::*[1]' "$app/Contents/Info.plist")" = browser-theme
  cp ${launcher}/bin/helium-browser "$app/Contents/MacOS/browser-theme"
''
