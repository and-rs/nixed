{
  callPackage,
  stdenv,
  writeShellScriptBin,
  browser,
}:
let
  theme = callPackage ./browser-theme { };
  limits = callPackage ./browser-limits { };
  installer = callPackage ./install-crx.nix {
    inherit browser;
    browserLimits = if stdenv.hostPlatform.isDarwin then limits else null;
    name = "helium-install-crx";
  };
in
writeShellScriptBin "helium-browser" ''
  ${
    if stdenv.hostPlatform.isLinux then
      ''
        boundaries="$(${limits}/bin/browser-limits-rules extension)" || exit 1
      ''
    else
      ""
  }
  exec ${theme}/bin/browser-theme --install-extensions ${installer}/bin/helium-install-crx \
    launch -- ${browser} ${
      if stdenv.hostPlatform.isLinux then ''--load-extension="$boundaries"'' else ""
    } "$@"
''
