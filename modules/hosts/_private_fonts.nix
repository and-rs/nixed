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
  privateFonts = import ../packages/_private_fonts.nix { inherit pkgs lib; };
  netrcPath = "/etc/nix/nixed-netrc";
in
{
  options.nixed.features.privateFonts.enable = lib.mkOption {
    type = lib.types.bool;
    default = false;
    description = "Fetch and install private fonts from the GitHub-authenticated S3 assets endpoint.";
  };

  config = lib.mkIf cfg.enable (
    lib.mkMerge [
      {
        assertions = [
          {
            assertion = privateFonts.configured;
            message = "Populate modules/packages/_private_fonts_manifest.nix via 'just aws fonts-migrate' before enabling nixed.features.privateFonts.enable.";
          }
        ];

        nix.settings.netrc-file = netrcPath;
        fonts.packages = privateFonts.packages;
      }
      (lib.optionalAttrs isLinux {
        fonts.fontconfig.enable = true;
        systemd.tmpfiles.rules = [
          "f ${netrcPath} 0600 and-rs users -"
        ];
      })
      (lib.optionalAttrs isDarwin {
        system.activationScripts.postActivation.text = ''
          if [ ! -e ${lib.escapeShellArg netrcPath} ]; then
            install -d -m 755 "$(dirname ${lib.escapeShellArg netrcPath})"
            install -o and-rs -m 600 /dev/null ${lib.escapeShellArg netrcPath}
          fi
        '';
      })
    ]
  );
}
