{
  config,
  inputs,
  self,
  ...
}:
let
  linuxSystem = "x86_64-linux";
  pkgs = config.nixed.amadeusPkgs;
  stablePkgs = inputs.stable.legacyPackages.${linuxSystem};
  amane = self.packages.${linuxSystem}.amane_amadeus;
  # The upstream overlay reads the deprecated pkgs.system on x86_64.
  nixgl = import inputs.nixgl { inherit pkgs; };

  homeModules =
    config.nixed.home.commonModules
    ++ config.nixed.home.linuxModules
    ++ [
      config.flake.modules.home.gitWork
      config.flake.modules.home.xremap
      {
        xdgConfig = {
          "systemd/user/amane.service" = "${amane}/lib/systemd/user/amane.service";
          "systemd/user/graphical-session.target.wants/amane.service" =
            "${amane}/lib/systemd/user/amane.service";
        };
      }
    ];

  evaluatedHome = config.nixed.home.evalHome {
    inherit pkgs;
    modules = homeModules;
  };

  commonPackages =
    (import ../packages/_terminal.nix { inherit pkgs inputs; })
    ++ (import ../packages/_tooling.nix { inherit pkgs; });

  hostIntegratedHyprlock = import ./_amadeus/hyprlock.nix { inherit pkgs; };
  hostIntegratedGoogleChrome = import ./_amadeus/google-chrome.nix { inherit pkgs; };
  amadeusSyncFonts = config.nixed.mkAmadeusFontSync pkgs;
  amadeusInstallSession = import ./_amadeus/niri-session.nix { inherit pkgs; };

  # Keep flake inputs needed by `amadeus-switch` alive across GC (skip NixOS-only obs-rev).
  amadeusInputs = pkgs.writeTextDir "share/nixed/amadeus_inputs" (
    pkgs.lib.concatLines (
      map toString (
        builtins.attrValues (
          builtins.removeAttrs inputs [
            "self"
            "obs-rev"
          ]
        )
      )
    )
  );
  sharedFonts = config.nixed.fontPackages pkgs;
  privateFonts = import ../packages/_private_fonts.nix {
    inherit pkgs;
    inherit (pkgs) lib;
  };
in
{
  flake.hjemConfigurations.amadeus.manifest =
    home:
    pkgs.writeText "amadeus-hjem-manifest.json" (
      builtins.toJSON (
        config.nixed.home.mkHjemManifest {
          inherit pkgs home;
          modules = homeModules;
        }
      )
    );

  perSystem =
    {
      config,
      lib,
      system,
      ...
    }:
    {
      packages = lib.optionalAttrs (system == linuxSystem) {
        hjem = inputs.hjem.packages.${system}.hjem;
        amadeus-switch-tools = pkgs.symlinkJoin {
          name = "amadeus-switch-tools";
          paths = [
            pkgs.rom
            pkgs.dix
          ];
        };
        amadeus = pkgs.symlinkJoin {
          name = "user-tools";

          paths =
            commonPackages
            ++ evaluatedHome.packages
            ++ sharedFonts
            ++ privateFonts
            ++ [
              amadeusInputs
              config.formatter
              config.packages.amadeus-switch-tools
              (stablePkgs.azure-cli.override {
                withExtensions = [
                  stablePkgs.azure-cli-extensions.azure-devops
                  stablePkgs.azure-cli-extensions.databricks
                  stablePkgs.azure-cli-extensions.resource-graph
                ];
              })
              (pkgs.rofi.override { plugins = [ pkgs.rofi-calc ]; })

              pkgs.podman
              pkgs.terraform

              pkgs.gpu-screen-recorder
              pkgs.polkitz
              pkgs.ffmpeg
              pkgs.slurp
              pkgs.mpv

              pkgs.awww
              config.packages.hjem
              config.packages.amane_amadeus
              pkgs.niri
              pkgs.grim
              pkgs.satty
              pkgs.imv
              pkgs.xremap
              pkgs.zathura
              pkgs.hypridle
              hostIntegratedHyprlock
              amadeusSyncFonts
              amadeusInstallSession
              pkgs.playerctl
              pkgs.pwvucontrol
              hostIntegratedGoogleChrome
              pkgs.spotify
              (pkgs.callPackage ../../apps/browser/install-crx.nix {
                name = "amadeus-chrome-extensions";
                browser = "${pkgs.google-chrome}/bin/google-chrome-stable";
                systemRegistry = "/usr/share/google-chrome/extensions";
              })
              pkgs.mactahoe-gtk-theme
              pkgs.xwayland-satellite
              pkgs.xdg-desktop-portal-gnome
              pkgs.xdg-desktop-portal-gtk
              pkgs.xdg-desktop-portal

              pkgs.uv
              pkgs.ty
              pkgs.ruff

              (nixgl.nixGLCommon nixgl.nixGLMesa)
            ];
        };
      };
    };
}
