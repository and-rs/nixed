{ lib, ... }:
{
  options.nixed.features.obs.enable = lib.mkEnableOption "OBS and its private S3 binary cache";

  config.nixed.features = {
    obs.enable = false;
    privateFonts.enable = true;
    hetzner.enable = true;
  };
}
