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
      ./_common.nix
      ./_nixos/configuration.nix
      inputs.xremap.nixosModules.default
      inputs.home-manager.nixosModules.home-manager
      self.nixosModules.amane
      {
        nixpkgs.overlays = [
          config.nixed.overlays.shared
          config.nixed.overlays.nixos
        ];
        home-manager.useGlobalPkgs = true;
        home-manager.useUserPackages = true;
        home-manager.backupFileExtension = "backup";
        home-manager.extraSpecialArgs = {
          inherit inputs;
          isLinux = true;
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
