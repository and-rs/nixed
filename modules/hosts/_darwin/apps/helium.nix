{ pkgs, ... }:
let
  version = "0.23.1.1";

  helium = pkgs.stdenvNoCC.mkDerivation {
    pname = "helium-browser";
    inherit version;

    src = pkgs.fetchurl {
      url = "https://github.com/imputnet/helium-macos/releases/download/${version}/helium_${version}_arm64-macos.dmg";
      hash = "sha256-rMWYX6LRXcb5YFqplCWcWPY/hE2+4Saz/bsfRZyEclU=";
    };

    nativeBuildInputs = [ pkgs.undmg ];
    dontUnpack = true;
    # Keeps the notarized Developer ID signature intact.
    dontFixup = true;

    installPhase = ''
      runHook preInstall
      undmg $src
      mkdir -p $out/Applications
      cp -R Helium.app $out/Applications/
      runHook postInstall
    '';

    meta = {
      description = "A fast and lightweight web browser";
      homepage = "https://github.com/imputnet/helium";
      license = pkgs.lib.licenses.gpl3Plus;
      platforms = [ "aarch64-darwin" ];
    };
  };
in
{
  environment.systemPackages = [
    (import ../../../../apps/browser/browser-theme/darwin.nix { inherit pkgs helium; })
  ];
}
