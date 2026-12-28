{ config, inputs, ... }:
let
  darwinSystem = "aarch64-darwin";
  homeModules = [
    config.flake.modules.home.alacritty
    config.flake.modules.home.btop
    config.flake.modules.home.cli
    config.flake.modules.home.colors
    config.flake.modules.home.dainemo
    config.flake.modules.home.git
    config.flake.modules.home.macos
    config.flake.modules.home.nushell
    config.flake.modules.home.opencode
    config.flake.modules.home.revdiff
    config.flake.modules.home.yazi
  ];
in
{
  flake.darwinConfigurations.M1 = inputs.nix-darwin.lib.darwinSystem {
    system = darwinSystem;
    specialArgs = { inherit inputs; };
    modules = [
      ./_darwin/configuration.nix
      ./_common.nix
      { nixpkgs.overlays = [ config.nixed.overlays.shared ]; }
      inputs.home-manager.darwinModules.home-manager
      {
        home-manager.useGlobalPkgs = true;
        home-manager.useUserPackages = true;
        home-manager.extraSpecialArgs = {
          inherit inputs;
          isLinux = false;
        };
        home-manager.users.and-rs = {
          imports = [
            ./_home-manager/home.nix
            (config.nixed.home.mkHomeManagerModule { modules = homeModules; })
          ];
        };
      }
    ];
  };
}
