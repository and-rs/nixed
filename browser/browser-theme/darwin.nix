{ pkgs, helium }:
let
  theme = pkgs.callPackage ./default.nix { };
  tabSearch = pkgs.callPackage ../tab-search { };
  pageNavigation = pkgs.callPackage ../page-navigation { };
  browserLimits = pkgs.callPackage ../../browser/browser-limits { };
  original = "${helium}/Applications/Helium.app";
in
pkgs.runCommand "helium-themed" { nativeBuildInputs = [ pkgs.makeWrapper ]; } ''
  app="$out/Applications/Helium.app"
  mkdir -p "$app/Contents/MacOS"
  ln -s ${original}/Contents/Resources "$app/Contents/Resources"
  ${pkgs.libplist}/bin/plistutil -i ${original}/Contents/Info.plist -f xml \
    | ${pkgs.xmlstarlet}/bin/xmlstarlet ed \
      -u '/plist/dict/key[.="CFBundleExecutable"]/following-sibling::*[1][self::string]' \
      -v browser-theme > "$app/Contents/Info.plist"
  test "$(${pkgs.xmlstarlet}/bin/xmlstarlet sel -t -v '/plist/dict/key[.="CFBundleExecutable"]/following-sibling::*[1]' "$app/Contents/Info.plist")" = browser-theme
  makeWrapper ${theme}/bin/browser-theme "$app/Contents/MacOS/browser-theme" \
    --run 'boundaries="$(${browserLimits}/bin/browser-limits-rules extension)" || exit 1' \
    --add-flags 'launch -- ${original}/Contents/MacOS/Helium' \
    --add-flags '--load-extension=${tabSearch}/share/tab-search,${pageNavigation}/share/page-navigation,"$boundaries"'
''
