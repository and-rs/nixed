{
  config,
  options,
  lib,
  pkgs,
  ...
}:
let
  isLinux = options ? systemd;
  cfg = config.nixed.features.privateFonts;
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
        nix.settings.netrc-file = "/etc/nix/nixed-netrc";
        fonts.packages = import ../packages/_private_fonts.nix { inherit pkgs lib; };
      }
      (lib.optionalAttrs isLinux {
        fonts.fontconfig.enable = true;
      })
    ]
  );
}
