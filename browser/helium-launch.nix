{
  callPackage,
  writeShellScriptBin,
  browser,
}:
let
  theme = callPackage ./browser-theme { };
  limits = callPackage ./browser-limits { };
  installer = callPackage ./install-crx.nix {
    inherit browser;
    name = "helium-install-crx";
  };
in
writeShellScriptBin "helium-browser" ''
  boundaries="$(${limits}/bin/browser-limits-rules extension)" || exit 1
  exec ${theme}/bin/browser-theme --install-extensions ${installer}/bin/helium-install-crx \
    launch -- ${browser} --load-extension="$boundaries" "$@"
''
