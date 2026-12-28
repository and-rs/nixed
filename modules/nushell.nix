{ ... }:
{
  flake.modules.home.nushell =
    { ... }:
    let
      # Nushell resolves relative imports from the real paths of its modules.
      nushell = "${./_nushell}";
    in
    {
      xdgConfig = {
        "nushell/config.nu" = "${nushell}/config.nu";
        "nushell/completions" = "${nushell}/completions";
        "nushell/execs" = "${nushell}/execs";
        "nushell/forgit" = "${nushell}/forgit";
        "nushell/nushelter" = "${nushell}/nushelter";
        "nushell/settings" = "${nushell}/settings";
        "nushell/utils/palette.nu" = ./theme/palette.nu;
        "oh_my_posh/config.yaml" = ./_nushell/oh_my_posh.yaml;
      };
    };
}
