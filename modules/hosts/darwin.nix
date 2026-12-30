{
  config,
  inputs,
  self,
  ...
}:
let
  darwinSystem = "aarch64-darwin";
  homeModules = config.nixed.home.commonModules ++ [
    config.flake.modules.home.macos
  ];
in
{
  flake.darwinConfigurations.M1 = inputs.nix-darwin.lib.darwinSystem {
    system = darwinSystem;
    specialArgs = {
      inherit inputs self;
      inherit (config.nixed) fontPackages;
    };
    modules = [
      inputs.agenix.darwinModules.default
      inputs.hjem.darwinModules.default
      ./_darwin/configuration.nix
      ./_common.nix
      {
        nixpkgs.overlays = [ config.nixed.overlays.shared ];
        hjem.users.and-rs = {
          imports = [
            (config.nixed.home.mkHjemModule { modules = homeModules; })
          ];
        };
      }
    ];
  };
}
