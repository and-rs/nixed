{ ... }:
{
  flake.modules.home.nushell =
    { ... }:
    {
      xdgConfig = {
        "nushell/config.nu" = ./_nushell/config.nu;
        "nushell/completions" = ./_nushell/completions;
        "nushell/execs" = ./_nushell/execs;
        "nushell/forgit" = ./_nushell/forgit;
        "nushell/nushelter" = ./_nushell/nushelter;
        "nushell/settings" = ./_nushell/settings;
        "nushell/utils/palette.nu" = ./theme/palette.nu;
        "oh_my_posh/config.yaml" = ./_nushell/oh_my_posh.yaml;
      };
    };
}
