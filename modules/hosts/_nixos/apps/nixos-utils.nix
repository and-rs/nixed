{
  pkgs,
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
