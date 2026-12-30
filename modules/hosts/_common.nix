{
  pkgs,
  inputs,
  self,
  ...
}:
{
  imports = [
    ./_hetzner.nix
    ./_private_fonts.nix
    ../packages/_yt-dlp.nix
    ../packages/_python.nix
  ];

  hjem.clobberByDefault = true;

  environment.systemPackages =
    (import ../packages/_terminal.nix { inherit pkgs inputs; })
    ++ (import ../packages/_tooling.nix { inherit pkgs; })
    ++ [
      pkgs.nh
      self.formatter.${pkgs.stdenv.hostPlatform.system}
    ];
  environment.pathsToLink = [ "/share/direnv-instant" ];

  nix.settings.warn-dirty = false;
  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];
  nixpkgs.config.allowUnfree = true;
  nix.optimise.automatic = true;

  nix.settings.download-buffer-size = 1 * 1024 * 1024 * 1024;
}
