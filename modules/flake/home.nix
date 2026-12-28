{
  config,
  inputs,
  lib,
  ...
}:
let
  homeSchema =
    { lib, ... }:
    {
      options = {
        xdgConfig = lib.mkOption {
          type = lib.types.attrsOf lib.types.path;
          default = { };
          description = "Files relative to XDG_CONFIG_HOME.";
        };
        homeFiles = lib.mkOption {
          type = lib.types.attrsOf lib.types.path;
          default = { };
          description = "Files relative to HOME.";
        };
        packages = lib.mkOption {
          type = lib.types.listOf lib.types.package;
          default = [ ];
          description = "User packages provided by home modules.";
        };
      };
    };

  evalHome =
    {
      pkgs,
      modules,
      homeDir ? "",
    }:
    (lib.evalModules {
      specialArgs = {
        inherit pkgs inputs homeDir;
        inherit (pkgs.stdenv.hostPlatform) isDarwin isLinux;
        inherit (config.nixed)
          palette
          palettes
          paletteScript
          theme
          fonts
          radii
          ;
      };
      modules = [ homeSchema ] ++ modules;
    }).config;

  mkHjemManifest =
    {
      pkgs,
      modules,
      home,
      configHome,
    }:
    let
      evaluated = evalHome {
        inherit pkgs modules;
        homeDir = home;
      };
      toEntries =
        base: files:
        lib.mapAttrsToList (path: source: {
          type = "symlink";
          source = toString source;
          target = "${base}/${path}";
          clobber = false;
        }) files;
    in
    assert lib.assertMsg (
      lib.hasPrefix "/" home && lib.hasPrefix "/" configHome
    ) "Hjem dotfiles require absolute HOME and XDG_CONFIG_HOME paths; evaluate with --impure.";
    {
      version = 3;
      files = (toEntries configHome evaluated.xdgConfig) ++ (toEntries home evaluated.homeFiles);
    };

  mkHjemModule =
    { modules }:
    {
      config,
      pkgs,
      lib,
      ...
    }:
    let
      evaluated = evalHome {
        inherit pkgs modules;
        homeDir = lib.removeSuffix "/" (toString config.directory);
      };
    in
    {
      xdg.config.files = lib.mapAttrs (_: source: { inherit source; }) evaluated.xdgConfig;
      files = lib.mapAttrs (_: source: { inherit source; }) evaluated.homeFiles;
      packages = evaluated.packages;
    };
in
{
  nixed.home = {
    inherit evalHome mkHjemManifest mkHjemModule;
  };
}
