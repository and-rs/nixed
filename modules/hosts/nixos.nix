{
  config,
  inputs,
  self,
  ...
}:
let
  linuxSystem = "x86_64-linux";
  homeModules = [
    config.flake.modules.home.alacritty
    config.flake.modules.home.btop
    config.flake.modules.home.cli
    config.flake.modules.home.colors
    config.flake.modules.home.dainemo
    config.flake.modules.home.fonts
    config.flake.modules.home.git
    config.flake.modules.home.hypr
    config.flake.modules.home.niri
    config.flake.modules.home.nushell
    config.flake.modules.home.opencode
    config.flake.modules.home.revdiff
    config.flake.modules.home.rofi
    config.flake.modules.home.yazi
  ];
in
{
  perSystem =
    { lib, system, ... }:
    {
      packages = lib.optionalAttrs (system == linuxSystem) {
        obs-backgroundremoval = self.nixosConfigurations.default.pkgs.obs-backgroundremoval;
      };
    };

  flake.nixosConfigurations.default = inputs.nixpkgs.lib.nixosSystem {
    system = linuxSystem;
    specialArgs = {
      inherit inputs linuxSystem;
    };
    modules = [
      inputs.disko.nixosModules.disko
      inputs.agenix.nixosModules.default
      inputs.hjem.nixosModules.default
      ./_common.nix
      ./_nixos/configuration.nix
      inputs.xremap.nixosModules.default
      self.nixosModules.amane
      self.nixosModules.xremap
      {
        nixpkgs.overlays = [
          config.nixed.overlays.shared
          config.nixed.overlays.nixos
        ];
        hjem.users.and-rs = {
          imports = [
            (config.nixed.home.mkHjemModule { modules = homeModules; })
          ];
        };
      }
    ];
  };
}
