{ pkgs, inputs }:
let
  stablePkgs = inputs.stable.legacyPackages.${pkgs.stdenv.hostPlatform.system};

  commonPackages =
    (import ../common/terminal.nix { inherit pkgs inputs; })
    ++ (import ../common/tooling.nix { inherit pkgs; });

  hostIntegratedHyprlock = import ./hyprlock.nix { inherit pkgs; };
  hostIntegratedGoogleChrome = import ./google-chrome.nix { inherit pkgs; };
in
pkgs.symlinkJoin {
  name = "user-tools";

  paths = commonPackages ++ [
    (stablePkgs.azure-cli.override {
      withExtensions = [
        stablePkgs.azure-cli-extensions.azure-devops
        stablePkgs.azure-cli-extensions.databricks
        stablePkgs.azure-cli-extensions.resource-graph
      ];
    })
    (pkgs.rofi.override { plugins = [ pkgs.rofi-calc ]; })

    pkgs.jujutsu
    pkgs.podman
    pkgs.terraform

    pkgs.gpu-screen-recorder
    pkgs.polkitz
    pkgs.ffmpeg
    pkgs.slurp
    pkgs.mpv

    pkgs.awww
    pkgs.amane
    pkgs.niri
    pkgs.grim
    pkgs.satty
    pkgs.imv
    pkgs.xremap
    pkgs.zathura
    pkgs.hypridle
    hostIntegratedHyprlock
    pkgs.playerctl
    pkgs.pwvucontrol
    hostIntegratedGoogleChrome
    pkgs.spotify
    (pkgs.callPackage ../browser/install-crx.nix {
      name = "amadeus-chrome-extensions";
      browser = "${pkgs.google-chrome}/bin/google-chrome-stable";
      systemRegistry = "/usr/share/google-chrome/extensions";
    })
    pkgs.inter
    pkgs.mactahoe-gtk-theme
    pkgs.xwayland-satellite
    pkgs.xdg-desktop-portal-gnome
    pkgs.xdg-desktop-portal-gtk
    pkgs.xdg-desktop-portal

    # fonts
    pkgs.recursive
    pkgs.monaspace
    pkgs.kode-mono
    (pkgs.google-fonts.override { fonts = [ "Spline Sans Mono" ]; })
    pkgs.commit-mono
    pkgs.maple-mono.truetype-autohint

    pkgs.uv
    pkgs.ty
    pkgs.ruff

    (pkgs.nixgl.nixGLCommon pkgs.nixgl.nixGLMesa)
  ];
}
