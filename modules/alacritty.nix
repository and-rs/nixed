{ ... }:
{
  flake.modules.home.alacritty =
    {
      pkgs,
      lib,
      isDarwin,
      palette,
      ...
    }:
    let
      inherit (pkgs.formats.toml { }) generate;

      # Nix double-quoted strings do not support Unicode escapes.
      escape = builtins.fromJSON ''"\u001b"'';
      ctrlD = builtins.fromJSON ''"\u0004"'';
      ctrlU = builtins.fromJSON ''"\u0015"'';
      ctrlW = builtins.fromJSON ''"\u0017"'';
      send = key: mods: chars: { inherit key mods chars; };
      editingMods = if isDarwin then "Option|Control" else "Super|Control";
      editingBindings = [
        (send "F" editingMods "${escape}f")
        (send "B" editingMods "${escape}b")
        (send "Enter" "Shift" "${escape}[13;2u")
      ];
      linuxClipboard = [
        {
          key = "V";
          mods = "Alt";
          action = "Paste";
        }
        {
          key = "C";
          mods = "Alt";
          action = "Copy";
        }
      ];
      linuxBindings = [
        (send "Backspace" "Super" ctrlW)
        (send "Backspace" "Alt" ctrlU)
        (send "H" "Super" "${escape}h")
        (send "J" "Super" "${escape}j")
        (send "K" "Super" "${escape}k")
        (send "L" "Super" "${escape}l")
      ];
      darwinBindings = [
        (send "M" "Super" "${escape}m")
        (send "U" "Super|Control" "${escape}${ctrlU}")
        (send "D" "Super|Control" "${escape}${ctrlD}")
      ];

      mono = {
        family = "Rec Mono Linear";
      };
      italic = {
        family = "Rec Mono Casual";
      };
      config = {
        general.import = [ "themes/current.toml" ];
        terminal.shell = if isDarwin then "/run/current-system/sw/bin/nu" else "nu";
        cursor = {
          style.blinking = "Never";
          thickness = if isDarwin then 0.3 else 0.25;
        };
        font =
          if isDarwin then
            {
              size = 15.5;
              offset = {
                y = 7;
                x = 0;
              };
              glyph_offset = {
                y = 5;
                x = 0;
              };
              normal.family = "Maple Mono";
            }
          else
            {
              size = 12;
              offset = {
                y = 5;
                x = 1;
              };
              glyph_offset = {
                y = 3;
                x = 1;
              };
              normal = mono;
              bold = mono;
              inherit italic;
              bold_italic = italic;
            };
        window = {
          title = "Terminalino";
          dynamic_padding = true;
          padding = {
            x = if isDarwin then 8 else 0;
            y = 0;
          };
        }
        // lib.optionalAttrs isDarwin {
          decorations = "Buttonless";
          option_as_alt = "Both";
        };
        keyboard.bindings =
          lib.optionals (!isDarwin) linuxClipboard
          ++ editingBindings
          ++ (if isDarwin then darwinBindings else linuxBindings);
      }
      // lib.optionalAttrs isDarwin { env.TERM = "alacritty"; };

      normal = lib.getAttrs [
        "black"
        "red"
        "green"
        "yellow"
        "blue"
        "magenta"
        "cyan"
        "white"
      ] palette;
      colors = {
        primary = {
          background = palette.bg;
          foreground = palette.fg;
        };
        cursor = {
          text = palette.cursor_text;
          inherit (palette) cursor;
        };
        selection = {
          text = palette.fg;
          background = palette.selection;
        };
        inherit normal;
        bright = normal // {
          black = palette.bright_black;
        };
      };
    in
    {
      xdgConfig = {
        "alacritty/alacritty.toml" = generate "alacritty.toml" config;
        "alacritty/themes/current.toml" = generate "alacritty_theme.toml" { inherit colors; };
      };
    };
}
