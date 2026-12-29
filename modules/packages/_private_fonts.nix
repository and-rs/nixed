{ pkgs, lib }:
let
  manifest = import ./_private_fonts_manifest.nix;
  baseUrl = lib.removeSuffix "/" (manifest.baseUrl or "");
  fonts = manifest.fonts or { };

  mkFont =
    name: hash:
    if !builtins.isString hash || hash == "" then
      throw "Invalid private fonts manifest: missing SRI hash for '${name}'."
    else
      pkgs.stdenvNoCC.mkDerivation {
        pname = "private-font-${name}";
        version = "1";
        # Use builtins.fetchurl so nix-daemon's netrc-file authenticates the
        # request (pkgs.fetchurl runs curl inside the build sandbox without it).
        src = builtins.fetchurl {
          url = "${baseUrl}/fonts/${name}.tar.gz";
          sha256 = hash;
        };
        dontUnpack = true;
        installPhase = ''
          runHook preInstall
          mkdir -p "$out/share/fonts/PrivateFonts/${name}"
          tar --extract --gzip --file "$src" \
            --directory "$out/share/fonts/PrivateFonts/${name}" \
            --strip-components=1
          runHook postInstall
        '';
      };
in
if baseUrl == "" then
  throw "Invalid private fonts manifest: baseUrl must be a non-empty URL."
else if !builtins.isAttrs fonts || fonts == { } then
  throw "Invalid private fonts manifest: fonts must be a non-empty attrset of name -> SRI hash."
else
  lib.mapAttrsToList mkFont fonts
