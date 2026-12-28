{ config, ... }:
{
  perSystem =
    { lib, system, ... }:
    {
      packages = lib.optionalAttrs (system == "x86_64-linux") {
        private-fonts = import ./_private-fonts.nix { pkgs = config.nixed.amadeusPkgs; };
      };
    };
}
