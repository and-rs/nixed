{ ... }:
{
  flake.modules.home.hypr =
    {
      pkgs,
      lib,
      palette,
      paletteScript,
      fonts,
      radii,
      ...
    }:
    let
      largeRadius = toString (radii.unit * radii.multiplier * radii.large);
      stripHash = lib.removePrefix "#";

      awwwQuery = pkgs.writeShellScript "awww_query.sh" ''
        timeout 1s awww query --all 2>/dev/null |
            awk -F'currently displaying: image: ' 'NF > 1 { print $2; exit }'
      '';

      hyprlockLaunch = pkgs.writeShellScript "hyprlock_launch" ''
        set -euo pipefail

        runtime_dir="''${XDG_RUNTIME_DIR:-}"
        config_home="''${XDG_CONFIG_HOME:-''${HOME:?HOME must be set}/.config}"
        template_config="$config_home/hypr/hyprlock.conf"

        if [[ -z "$runtime_dir" || ! -d "$runtime_dir" ]]; then
            printf '%s\n' 'hyprlock-launch: XDG_RUNTIME_DIR is unavailable' >&2
            exit 1
        fi

        if [[ ! -r "$template_config" ]]; then
            printf 'hyprlock-launch: config not found: %s\n' "$template_config" >&2
            exit 1
        fi

        if ! command -v hyprlock >/dev/null; then
            printf '%s\n' 'hyprlock-launch: hyprlock is not in PATH' >&2
            exit 1
        fi

        umask 077
        exec 9>"$runtime_dir/hyprlock-launch.lock"

        if ! flock -n 9; then
            exit 0
        fi

        if pgrep -x hyprlock >/dev/null; then
            exit 0
        fi

        main_monitor="$(niri msg --json focused-output 2>/dev/null | jq -er '.name | strings | select(length > 0)' 2>/dev/null || true)"

        if [[ -z "$main_monitor" ]]; then
            main_monitor="$(niri msg --json outputs 2>/dev/null | jq -er '
            to_entries
            | map(select(.value.logical != null))
            | sort_by(.value.logical.x, .value.logical.y)
            | .[0].key
          ' 2>/dev/null || true)"
        fi

        # Output names are inserted into Hyprlang without quoting. Fall back to all
        # outputs rather than risk producing an invalid lock configuration.
        if [[ ! "$main_monitor" =~ ^[[:alnum:]_.-]+$ ]]; then
            main_monitor=""
        fi

        runtime_config="$(mktemp "$runtime_dir/hyprlock.XXXXXX.conf")"
        cleanup() {
            rm -f "$runtime_config"
        }
        trap cleanup EXIT HUP INT TERM

        printf '$main_monitor = %s\nsource = %s\n' "$main_monitor" "$template_config" >"$runtime_config"

        hyprlock --config "$runtime_config"
      '';

      hypridleConf = pkgs.writeText "hypridle.conf" ''
        general {
            lock_cmd = "$HOME/.config/hypr/hyprlock_launch"
            before_sleep_cmd = "$HOME/.config/hypr/hyprlock_launch"
            after_sleep_cmd = niri msg action power-on-monitors
            inhibit_sleep = 2
        }

        listener {
            timeout = 120
            on-timeout = niri msg action power-off-monitors
            on-resume = niri msg action power-on-monitors
        }

        listener {
            timeout = 125
            on-timeout = "$HOME/.config/hypr/hyprlock_launch"
        }

        listener {
            timeout = 180
            on-timeout = systemctl suspend
        }
      '';

      hyprlockConf =
        pkgs.runCommand "hyprlock.conf"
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
            surface3="$(jq -er '.surface3 | ltrimstr("#")' <<< "$surfaces")"

            cat > "$out" <<EOF
            \$font = ${fonts.ui}
            \$font_clock = ${fonts.ui}:style=Semibold
            \$shadow_passes = 1
            \$shadow_size = 1
            \$shadow_color = rgba(000000aa)
            \$shadow_boost = 1.4

            general {
                hide_cursor = true
            }

            # Keep authentication feedback immediate and unambiguous.
            animations {
                enabled = false
            }

            # Load the current wallpaper at lock time, falling back to Niri's backdrop.
            background {
                monitor =
                color = rgba(''${surface3}ff)
                reload_cmd = ~/.config/hypr/awww_query.sh
                reload_time = -1
                blur_passes = 2
                blur_size = 8
            }

            # The interactive surface lives only on the built-in display.
            input-field {
                monitor = \$main_monitor
                size = 280, 52
                outline_thickness = 2
                inner_color = rgba(${stripHash palette.bg}e6)
                outer_color = rgba(${stripHash palette.blue}ff)
                check_color = rgba(${stripHash palette.green}ff)
                fail_color = rgba(${stripHash palette.red}ff)
                font_color = rgba(${stripHash palette.fg}ff)
                font_family = \$font
                rounding = ${largeRadius}
                fade_on_empty = false
                placeholder_text = Enter Password
                check_text = Authenticating...
                fail_text = Incorrect password
                dots_size = 0.28
                dots_spacing = 0.25
                position = 0, -380
                halign = center
                valign = center
            }

            # big clock
            label {
                monitor = \$main_monitor
                text = \$TIME
                color = rgba(f5f5f7ff)
                font_size = 124
                font_family = \$font_clock
                shadow_passes = \$shadow_passes
                shadow_size = \$shadow_size
                shadow_color = \$shadow_color
                shadow_boost = \$shadow_boost
                position = 0, 280
                halign = center
                valign = center
            }

            # current date
            label {
                monitor = \$main_monitor
                text = cmd[update:60000] date +"%A, %B %-d"
                color = rgba(ebebf0ff)
                font_size = 26
                font_family = \$font
                shadow_passes = \$shadow_passes
                shadow_size = \$shadow_size
                shadow_color = \$shadow_color
                shadow_boost = \$shadow_boost
                position = 0, 375
                halign = center
                valign = center
            }
            EOF
          '';
    in
    {
      xdgConfig = {
        "hypr/awww_query.sh" = awwwQuery;
        "hypr/hyprlock_launch" = hyprlockLaunch;
        "hypr/hypridle.conf" = hypridleConf;
        "hypr/hyprlock.conf" = hyprlockConf;
      };
    };
}
