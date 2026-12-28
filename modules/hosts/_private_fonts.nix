{
  config,
  options,
  lib,
  pkgs,
  ...
}:
let
  isDarwin = options ? launchd;
  isLinux = options ? systemd;
  cfg = config.nixed.features.privateFonts;
  privateFonts = import ../packages/_private-fonts.nix { inherit pkgs; };
  homeDir = lib.removeSuffix "/" (toString config.users.users.and-rs.home);
  identity = "${homeDir}/.ssh/${if isLinux then "agenix" else "agenix-darwin"}";
  fontRoot =
    if isLinux then
      "${homeDir}/.local/share/fonts/PrivateFonts"
    else
      "${homeDir}/Library/Fonts/PrivateFonts";

  syncScript =
    if cfg.enable then
      ''
        ${privateFonts}/bin/private-fonts-sync \
          --identity ${lib.escapeShellArg identity} \
          --font-root ${lib.escapeShellArg fontRoot}
      ''
    else
      ''
        rm -rf -- ${lib.escapeShellArg fontRoot}
        ${lib.optionalString isLinux "${pkgs.fontconfig}/bin/fc-cache --force"}
      '';

  syncRunner = pkgs.writeShellScript "sync-private-fonts" ''
    set -euo pipefail
    export HOME=${lib.escapeShellArg homeDir}
    ${syncScript}
  '';
in
{
  options.nixed.features.privateFonts.enable = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = "Deploy the repository's private fonts.";
  };

  config = lib.mkMerge [
    {
      environment.systemPackages = lib.mkIf cfg.enable [ privateFonts ];
    }
    (lib.optionalAttrs isLinux {
      fonts.fontconfig.enable = true;

      system.activationScripts.syncPrivateFonts = {
        deps = [ "users" ];
        text = ''
          ${pkgs.util-linux}/bin/runuser -u and-rs -- ${syncRunner}
        '';
      };
    })
    (lib.optionalAttrs isDarwin {
      system.activationScripts.postActivation.text = ''
        /usr/bin/sudo -H -u and-rs ${syncRunner}
      '';
    })
  ];
}
