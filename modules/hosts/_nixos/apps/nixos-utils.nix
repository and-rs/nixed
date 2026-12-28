{
  pkgs,
  config,
  ...
}:
{
  environment.systemPackages = with pkgs; [
    # terminal
    tailwindcss_4
    file
    glab
    dex
    bc

    kdePackages.qt6ct
    kdePackages.qtbase
    kdePackages.qttools
    kdePackages.qtdeclarative

    # needed for winboat
    freerdp
    docker-compose
  ];

  virtualisation.docker = {
    package = pkgs.docker_29;
    rootless = {
      enable = true;
      setSocketVariable = true;
    };
  };
}
