{ lib, ... }:
let
  buildRofiDesktop =
    pkgs:
    pkgs.stdenv.mkDerivation {
      pname = "rofi-desktop";
      version = "0.1.0";
      src = ../apps/rofi;

      nativeBuildInputs = [
        pkgs.cmake
        pkgs.pkg-config
      ];

      buildInputs = [
        pkgs.nlohmann_json
        pkgs.rofi-unwrapped
        pkgs.glib
        pkgs.cairo
      ];

      meta = {
        description = "Native Rofi desktop menu and tabmemory plugin";
        platforms = lib.platforms.linux;
      };
    };
in
{
  perSystem =
    { pkgs, system, ... }:
    {
      packages = lib.optionalAttrs (pkgs.stdenv.hostPlatform.isLinux && system == "x86_64-linux") {
        rofi-desktop = buildRofiDesktop pkgs;
      };
    };

  flake.modules.home.rofi =
    {
      pkgs,
      lib,
      palette,
      paletteScript,
      radii,
      ...
    }:
    let
      rofiDesktop = buildRofiDesktop pkgs;
      compactRadius = toString (radii.unit * radii.multiplier * radii.compact);
      smallRadius = toString (radii.unit * radii.multiplier * radii.small);

      rofiConfig = pkgs.writeText "rofi-config.rasi" ''
        configuration {
            location: 0;
            show-icons: false;
            terminal: "alacritty";

            kb-element-next: "";
            kb-element-prev: "";
            kb-mode-previous: "Control+h,ISO_Left_Tab";
            kb-mode-next: "Control+l,Tab";
            kb-row-down: "Down,Control+n,Control+j";
            kb-row-up: "Up,Control+p,Control+k";
            kb-remove-char-back: "BackSpace,Shift+BackSpace";
            kb-mode-complete: "";
            kb-remove-to-eol: "";
            kb-accept-entry: "Control+m,Return,KP_Enter";

            drun-display-format: "{name}";
            display-calc: "Calc";
            display-drun: "Apps";
            display-desktop: "Desktop";
            display-run: "Command";
            display-window: "Windows";
            sidebar-mode: true;
        }

        @theme "./monochrome.rasi"
      '';

      monochromeTheme =
        pkgs.runCommand "rofi-monochrome.rasi"
          {
            nativeBuildInputs = [
              pkgs.nushell
              pkgs.jq
            ];
          }
          ''
            set -o pipefail
            surfaces="$(nu --no-config-file ${paletteScript} surfaces \
              ${lib.escapeShellArg palette.bg} \
              ${lib.escapeShellArg palette.blue})"
            surface1="$(jq -er '.surface1' <<< "$surfaces")"
            surface2="$(jq -er '.surface2' <<< "$surfaces")"
            surface3="$(jq -er '.surface3' <<< "$surfaces")"
            surface5="$(jq -er '.surface5' <<< "$surfaces")"

            cat > "$out" <<EOF
            * {
                font: "SF Pro 11";
                width: 700px;
                height: 376px;
            }

            error-message {
                background-color: $surface1;
                padding: 10px;
            }

            element-text, element-icon {
                background-color: inherit;
                text-color:       inherit;
            }

            window {
                border: 2px;
                border-radius: ${compactRadius}px;
                border-color: $surface5;
            }

            mainbox {
                background-color: $surface1;
            }

            inputbar {
                children: [prompt,entry];
                background-color: transparent;
                border-radius: ${compactRadius}px;
                padding: 1px;
            }

            prompt {
                background-color: ${palette.fg};
                text-color: ${palette.bg};
                padding: 6px;
                border-radius: ${compactRadius}px;
                margin: 10px 0px 0px 10px;
            }

            entry {
                padding: 6px 6px 6px 0px;
                margin: 10px 0px 0px 10px;
                text-color: ${palette.fg};
                background-color: transparent;
            }

            listview {
                lines: 10;
                columns: 1;
                margin: 10px 10px 9px 10px ;
                border: 0px 0px 1px 0px;
                border-color: $surface2;
                background-color: transparent;
            }

            element {
                padding: 6px;
                background-color: transparent;
                text-color: ${palette.fg};
            }

            element selected {
                border-radius: ${compactRadius}px;
                background-color:  ${palette.fg};
                text-color: ${palette.bg};
            }

            /* Niri uses active as a styling marker for disabled rows. */
            element selected.active {
                background-color: $surface3;
                text-color: ${palette.fg};
            }

            mode-switcher {
                background-color: transparent;
            }

            button {
                padding: 6px;
                margin: 0px 10px 10px 10px;

                background-color: transparent;
                text-color: ${palette.fg};

                border-radius: ${smallRadius}px;
                vertical-align: 0.5;
                horizontal-align: 0.5;
            }

            button selected {
                background-color: ${palette.fg};
                text-color: ${palette.bg};
            }

            message {
                background-color: transparent;
                margin: 10px 10px 0 10px;
                padding: 6px;
                border: 1px;
                border-radius: ${smallRadius}px;
                border-color: $surface3;
            }

            textbox {
                text-color: ${palette.fg};
                background-color: transparent;
            }
            EOF
          '';
    in
    {
      xdgConfig = {
        "rofi/config.rasi" = rofiConfig;
        "rofi/monochrome.rasi" = monochromeTheme;
        "rofi/rofi_menu" = "${rofiDesktop}/rofi_menu";
        "rofi/plugins/libtabmemory.so" = "${rofiDesktop}/plugins/libtabmemory.so";
      };
    };
}
