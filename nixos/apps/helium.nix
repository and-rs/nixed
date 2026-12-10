{
  lib,
  fetchurl,
  appimageTools,
  makeDesktopItem,
  symlinkJoin,
  callPackage,
}:
let
  pname = "helium-browser";
  version = "0.22.2.1";
  src = fetchurl {
    url = "https://github.com/imputnet/helium-linux/releases/download/${version}/helium-${version}-x86_64.AppImage";
    hash = "sha256-8JDIESU/1ovH64lLmCoL4iHRcB937UtT9hRkma+LrgQ=";
  };

  unwrapped = appimageTools.wrapType2 {
    inherit pname version src;
  };
  helium = callPackage ../../browser/helium-launch.nix {
    browser = "${unwrapped}/bin/helium-browser";
  };

  desktopItem = makeDesktopItem {
    name = "helium";
    icon = "helium";
    type = "Application";
    exec = "env TZ=America/Bogota ${helium}/bin/helium-browser %u";
    desktopName = "Helium Browser";
    categories = [
      "Network"
      "WebBrowser"
    ];
    comment = "A fast and lightweight web browser";
    terminal = false;
  };
in
symlinkJoin {
  name = pname;
  inherit version;
  paths = [
    helium
    unwrapped
    desktopItem
  ];

  meta = with lib; {
    description = "A fast and lightweight web browser";
    homepage = "https://github.com/imputnet/helium";
    license = licenses.gpl3Plus;
    mainProgram = "helium-browser";
    platforms = [ "x86_64-linux" ];
  };
}
