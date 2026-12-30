{
  config,
  inputs,
  self,
  ...
}:
let
  linuxSystem = "x86_64-linux";
  homeModules = config.nixed.home.commonModules ++ config.nixed.home.linuxModules;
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
      inherit inputs linuxSystem self;
      inherit (config.nixed) fonts fontPackages;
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
