{ lib, ... }:
{
  options.nixed = lib.mkOption {
    type = lib.types.lazyAttrsOf lib.types.raw;
    default = { };
    description = "Internal shared values and helpers across dendritic modules.";
  };

  config.systems = [
    "x86_64-linux"
    "aarch64-darwin"
  ];
}
