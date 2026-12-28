{ pkgs, lib }:
let
  manifest = import ./_private_fonts_manifest.nix;
  baseUrl = lib.removeSuffix "/" manifest.baseUrl;

  configured = baseUrl != "" && builtins.all (font: font.hash != "") manifest.fonts;

  mkFont =
    font:
    pkgs.stdenvNoCC.mkDerivation {
      pname = "private-font-${font.name}";
      version = "1";
      # Use builtins.fetchurl so nix-daemon's netrc-file authenticates the
      # request (pkgs.fetchurl runs curl inside the build sandbox without it).
      src = builtins.fetchurl {
        url = "${baseUrl}/fonts/${font.archive}";
        sha256 = font.hash;
      };
      dontUnpack = true;
      installPhase = ''
        runHook preInstall
        mkdir -p "$out/share/fonts/PrivateFonts/${font.name}"
        tar --extract --gzip --file "$src" \
          --directory "$out/share/fonts/PrivateFonts/${font.name}" \
          --strip-components=1
        runHook postInstall
      '';
    };

  byName = builtins.listToAttrs (
    map (font: {
      inherit (font) name;
      value = mkFont font;
    }) manifest.fonts
  );
in
{
  inherit configured byName;
  packages = builtins.attrValues byName;
}
