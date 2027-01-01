{ lib, ... }:
let
  # Type `palettes.` for LSP autocomplete.
  selected = palettes.github-dark;

  fonts = {
    ui = "SF Pro";
    uiSize = 10;
    mono = "Rec Mono Linear";
    monoSize = 10;
    terminal = "Wumpus Mono Pro";
    terminalBoldStyle = "Medium";
    terminalSize = 12;
  };

  radiusUnit = 0;
  radiusMultiplier = 1;
  scaleRadius = factor: radiusUnit * radiusMultiplier * factor;
  radii = {
    tiny = scaleRadius 1;
    small = scaleRadius 2;
    compact = scaleRadius 3;
    normal = scaleRadius 4;
    large = scaleRadius 8;
  };

  color = import ./_appearance/color.nix lib;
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

  palettes = {
    gothicana = {
      name = "gothicana";
      fg = "#ABADB4";
      blue = "#6C7793";
      magenta = "#9D71A7";
      red = "#FF6962";
      green = "#899586";
      yellow = "#FFB346";
      cyan = "#ABADB4";
      bg = "#18171D";
      cursor = "#ABADB4";
      cursor_text = "#18171D";
      selection = "#3D3C41";
      black = "#2A2A2F";
      white = "#DCCCEC";
      bright_black = "#7D7094";
    };

    tokyo-night-day = {
      name = "tokyo-night-day";
      fg = "#3760bf";
      blue = "#2e7de9";
      magenta = "#9854f1";
      red = "#c41c46";
      green = "#587539";
      yellow = "#a27629";
      cyan = "#007ea8";
      bg = "#e5e5e9";
      cursor = "#3760bf";
      cursor_text = "#ffffff";
      selection = "#b7c1e3";
      black = "#d0d5e3";
      white = "#3760bf";
      bright_black = "#777c92";
    };

    tokyo-night = {
      name = "tokyo-night";
      fg = "#c8d3f5";
      blue = "#82aaff";
      magenta = "#c099ff";
      red = "#ff757f";
      green = "#c3e88d";
      yellow = "#ffc777";
      cyan = "#86e1fc";
      bg = "#212330";
      cursor = "#c8d3f5";
      cursor_text = "#181a27";
      selection = "#2d3f76";
      black = "#181a27";
      white = "#c8d3f5";
      bright_black = "#727aac";
    };

    neovim-default = {
      name = "neovim-default";
      fg = "#e0e2ea";
      blue = "#a6dbff";
      magenta = "#ffcaff";
      red = "#ffc0b9";
      green = "#b3f6c0";
      yellow = "#fce094";
      cyan = "#8cf8f7";
      bg = "#14161b";
      cursor = "#e0e2ea";
      cursor_text = "#14161b";
      selection = "#4f5258";
      black = "#1b1e25";
      white = "#eef1f8";
      bright_black = "#79839c";
    };

    neovim-light = {
      name = "neovim-light";
      fg = "#14161b";
      blue = "#004c73";
      magenta = "#470045";
      red = "#590008";
      green = "#005523";
      yellow = "#6b5300";
      cyan = "#007373";
      bg = "#e0e2ea";
      cursor = "#000000";
      cursor_text = "#ffffff";
      selection = "#9b9ea4";
      black = "#d4d9e6";
      white = "#07080d";
      bright_black = "#5a78b9";
    };

    oxocarbon-dark = {
      name = "oxocarbon-dark";
      fg = "#f2f4f8";
      blue = "#78a9ff";
      magenta = "#be95ff";
      red = "#ee5396";
      green = "#25be6a";
      yellow = "#08bdba";
      cyan = "#33b1ff";
      bg = "#161616";
      cursor = "#f2f4f8";
      cursor_text = "#161616";
      selection = "#2a2a2a";
      black = "#282828";
      white = "#dfdfe0";
      bright_black = "#484848";
    };

    github-light = {
      name = "github-light";
      fg = "#1f2328";
      blue = "#0969da";
      magenta = "#8250df";
      red = "#cf222e";
      green = "#1a7f37";
      yellow = "#9a6700";
      cyan = "#1b7c83";
      bg = "#ffffff";
      cursor = "#1f2328";
      cursor_text = "#ffffff";
      selection = "#d0d7de";
      black = "#f6f8fa";
      white = "#1f2328";
      bright_black = "#656d76";
    };

    github-dark = {
      name = "github-dark";
      fg = "#e6edf3";
      blue = "#2f81f7";
      magenta = "#d2a8ff";
      red = "#ff7b72";
      green = "#3fb950";
      yellow = "#d29922";
      cyan = "#39c5cf";
      bg = "#0d1117";
      cursor = "#e6edf3";
      cursor_text = "#0d1117";
      selection = "#1f6feb";
      black = "#161b22";
      white = "#e6edf3";
      bright_black = "#8b949e";
    };

    nord-dark = {
      name = "nord-dark";
      fg = "#d8dee9";
      blue = "#81a1c1";
      magenta = "#b48ead";
      red = "#bf616a";
      green = "#a3be8c";
      yellow = "#ebcb8b";
      cyan = "#88c0d0";
      bg = "#2e3440";
      cursor = "#d8dee9";
      cursor_text = "#2e3440";
      selection = "#434c5e";
      black = "#3b4252";
      white = "#eceff4";
      bright_black = "#73829e";
    };

    flexoki-dark = {
      name = "flexoki-dark";
      fg = "#cecdc3";
      blue = "#4385be";
      magenta = "#ce5d97";
      red = "#d14d41";
      green = "#879a39";
      yellow = "#d0a215";
      cyan = "#3aa99f";
      bg = "#100f0f";
      cursor = "#cecdc3";
      cursor_text = "#100f0f";
      selection = "#403e3c";
      black = "#1c1b1a";
      white = "#cecdc3";
      bright_black = "#878580";
    };

    flexoki-light = {
      name = "flexoki-light";
      fg = "#100f0f";
      blue = "#205ea6";
      magenta = "#a02f6f";
      red = "#af3029";
      green = "#66800b";
      yellow = "#ad8301";
      cyan = "#24837b";
      bg = "#fffcf0";
      cursor = "#100f0f";
      cursor_text = "#fffcf0";
      selection = "#cecdc3";
      black = "#f2f0e5";
      white = "#100f0f";
      bright_black = "#6f6e69";
    };

    mfd-lumon = {
      name = "mfd-lumon";
      fg = "#79E8F4";
      blue = "#79E8F4";
      magenta = "#79E8F4";
      red = "#79E8F4";
      green = "#79E8F4";
      yellow = "#79E8F4";
      cyan = "#79E8F4";
      bg = "#0A1520";
      cursor = "#A0F0FF";
      cursor_text = "#0A1520";
      selection = "#122838";
      black = "#10212C";
      white = "#A0F0FF";
      bright_black = "#469FAE";
    };

    mfd-paper = {
      name = "mfd-paper";
      fg = "#001A0B";
      blue = "#001A0B";
      magenta = "#001A0B";
      red = "#001A0B";
      green = "#001A0B";
      yellow = "#001A0B";
      cyan = "#001A0B";
      bg = "#C5CFC1";
      cursor = "#001A0B";
      cursor_text = "#C5CFC1";
      selection = "#A0B0A0";
      black = "#AEB7AB";
      white = "#001008";
      bright_black = "#526653";
    };

    mfd-flir-bh = {
      name = "mfd-flir-bh";
      fg = "#2A2A2A";
      blue = "#2A2A2A";
      magenta = "#2A2A2A";
      red = "#2A2A2A";
      green = "#2A2A2A";
      yellow = "#2A2A2A";
      cyan = "#2A2A2A";
      bg = "#C4C4C4";
      cursor = "#2A2A2A";
      cursor_text = "#C4C4C4";
      selection = "#ACACAC";
      black = "#B0B0B0";
      white = "#2A2A2A";
      bright_black = "#606060";
    };

    mfd-scarlet = {
      name = "mfd-scarlet";
      fg = "#E86E5D";
      blue = "#E86E5D";
      magenta = "#E86E5D";
      red = "#E86E5D";
      green = "#E86E5D";
      yellow = "#E86E5D";
      cyan = "#E86E5D";
      bg = "#0C0404";
      cursor = "#EE7766";
      cursor_text = "#0C0404";
      selection = "#1A0808";
      black = "#2B110F";
      white = "#EE7766";
      bright_black = "#934336";
    };
  };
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
