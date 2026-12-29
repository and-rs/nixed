{ config, inputs, ... }:
let
  linuxSystem = "x86_64-linux";

  shared = final: prev: {
    polkitz = final.callPackage ../packages/_polkitz.nix {
      craneLib = inputs.crane.mkLib final;
      src = inputs.polkitz;
    };
    dainemo = config.nixed.buildDainemo final;
    corepack = inputs.stable.legacyPackages.${final.stdenv.hostPlatform.system}.corepack;
    bob-nvim = final.callPackage ../packages/_bob.nix { inherit (prev) bob-nvim; };
    c3ls = final.callPackage ../packages/_c3ls.nix { };
    phosphor-icons = final.callPackage ../packages/_phosphor_icons.nix { };
    mactahoe-gtk-theme =
      let
        release = "https://raw.githubusercontent.com/vinceliuice/MacTahoe-gtk-theme/2026-09-10/release";
        light = final.fetchurl {
          url = "${release}/MacTahoe-Light-solid.tar.xz";
          hash = "sha256-tz8apoq0V68X3927VzJBdYMw68a19xtDRH0bwjamw4A=";
        };
        dark = final.fetchurl {
          url = "${release}/MacTahoe-Dark-solid.tar.xz";
          hash = "sha256-udXwi1dr+t2smbbMgEIek/Z6t1xu3fJYWHSDwRCgiL4=";
        };
      in
      final.runCommand "mactahoe-gtk-theme-2026-09-10" { } ''
        mkdir -p "$out/share/themes"
        tar -xf ${light} -C "$out/share/themes"
        tar -xf ${dark} -C "$out/share/themes"
      '';
  };

  nixos = final: _prev: {
    docker-compose = inputs.stable.legacyPackages.${linuxSystem}.docker-compose;
    helium-browser = final.callPackage ../hosts/_nixos/apps/helium.nix { };
    asusctl = final.callPackage ../hosts/_nixos/apps/asusctl.nix { };
    obs-backgroundremoval =
      let
        pkgsPinned = import inputs.obs-rev {
          system = final.stdenv.hostPlatform.system;
          config.allowUnfree = true;
        };
      in
      pkgsPinned.callPackage ../hosts/_nixos/apps/obs-backgroundremoval.nix {
        obs-studio = final.obs-studio.override { cudaSupport = true; };
      };
  };

  amadeusPkgs = import inputs.nixpkgs {
    system = linuxSystem;
    config.allowUnfree = true;
    overlays = [
      inputs.nixgl.overlay
      shared
    ];
  };
in
{
  nixed.overlays = {
    inherit shared nixos;
  };
  nixed.amadeusPkgs = amadeusPkgs;
}
