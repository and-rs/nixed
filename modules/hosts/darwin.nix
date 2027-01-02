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
  homeModule = config.nixed.home.mkHjemModule { modules = homeModules; };
  sharedOverlay = config.nixed.overlays.shared;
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
      (
        { config, lib, ... }:
        let
          agents = config.launchd.user.agents;
          runAsPrimaryUser = program: ''
            /usr/bin/sudo --set-home --user=${lib.escapeShellArg config.system.primaryUser} -- ${lib.escapeShellArg program}
          '';
        in
        {
          nixpkgs.overlays = [ sharedOverlay ];
          hjem.users.and-rs.imports = [ homeModule ];

          # Reuse Hjem's activation programs without installing login items.
          environment.userLaunchAgents."org.hjem.activate.plist".enable = false;
          environment.userLaunchAgents."org.nix.link-nix-apps.plist".enable = false;

          # Run after /etc/profiles and launchd have been updated.
          system.activationScripts.postActivation.text = lib.mkBefore ''
            echo "Activating Hjem..." >&2
            ${runAsPrimaryUser agents.hjem-activate.serviceConfig.Program}
            echo "Linking Nix user apps..." >&2
            ${runAsPrimaryUser agents.link-nix-apps.serviceConfig.Program}
          '';
        }
      )
    ];
  };
}
