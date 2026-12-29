{ lib, ... }:
let
  color = import ./_appearance/color.nix lib;
  palettes = import ./_appearance/palettes.nix;

  # Type `palettes.` for LSP autocomplete.
  selected = palettes.neovim-light;

  fonts = {
    ui = "SF Pro";
    uiSize = 10;
    mono = "Rec Mono Linear";
    monoSize = 10;
    terminal = "Wumpus Mono Pro";
    terminalSize = 12;
  };

  radiusUnit = 2;
  radiusMultiplier = 1;
  scaleRadius = factor: radiusUnit * radiusMultiplier * factor;
  radii = {
    tiny = scaleRadius 1;
    small = scaleRadius 2;
    compact = scaleRadius 3;
    normal = scaleRadius 4;
    large = scaleRadius 8;
  };

  palette = color.enrich selected;
  luaKeys = [
    "fg"
    "yellow"
    "cyan"
    "surface0"
    "surface1"
    "surface2"
    "surface3"
    "surface4"
    "surface5"
    "bg"
    "cursor"
    "cursor_text"
    "selection"
    "black"
    "red"
    "green"
    "blue"
    "magenta"
    "white"
    "bright_black"
  ];
in
{
  nixed = {
    theme = selected.name;
    inherit
      palette
      color
      fonts
      radii
      ;
    palettes = lib.mapAttrs (_: color.enrich) palettes;
  };

  flake.modules.home.colors =
    {
      pkgs,
      palette,
      ...
    }:
    let
      exported = lib.getAttrs luaKeys palette;
      luaLines = [ "return {" ] ++ map (k: "  ${k} = \"${exported.${k}}\",") luaKeys ++ [ "}" ];
    in
    {
      xdgConfig = {
        "colors/current.json" = pkgs.writeText "colors-current.json" (builtins.toJSON exported);
        "colors/current.lua" = pkgs.writeText "colors-current.lua" (
          lib.concatStringsSep "\n" luaLines + "\n"
        );
      };
    };
}
