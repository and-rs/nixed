{ ... }:
let
  xremapConfig = {
    keypress_delay_ms = 5;

    modmap = [
      {
        name = "caps_ctrl";
        remap = {
          capslock = "ctrl_l";
        };
      }
    ];

    keymap = [
      {
        name = "post_select_all_backspace";
        mode = [ "post_select_all" ];
        remap = {
          "alt_l-backspace" = [
            "backspace"
            { set_mode = "default"; }
          ];
          backspace = [
            "backspace"
            { set_mode = "default"; }
          ];
        };
      }
      {
        name = "better_chrome_search";
        application.only = [
          "helium"
          "firefox"
          "google-chrome"
          "microsoft-edge"
        ];
        remap = {
          "alt_l-i" = "F6";
        };
      }
      {
        name = "wheres_my_tilde";
        remap = {
          "alt-apostrophe" = "grave";
        };
      }
      {
        name = "emacs_macos";
        application.not = [
          "imv"
          "krato"
          "com.mitchellh.ghostty"
          "com.mitchellh.ghostty-debug"
          "steam_app_813780"
          "org.pwmt.zathura"
          "Alacritty"
          "xfreerdp"
          "launcher"
          "neovide"
          "kitty"
        ];
        remap = {
          "ctrl_l-b" = "left";
          "ctrl_l-f" = "right";
          "ctrl_l-p" = "up";
          "ctrl_l-n" = "down";
          "ctrl_l-a" = "home";
          "ctrl_l-e" = "end";
          "ctrl_l-d" = "delete";
          "ctrl_l-k" = [
            "shift-end"
            "delete"
          ];
          "ctrl_l-u" = [
            "shift-home"
            "delete"
          ];
          "alt_l-backspace" = [
            "shift-home"
            "delete"
          ];
          "super-ctrl-b" = "ctrl-left";
          "super-ctrl-f" = "ctrl-right";
          "super-backspace" = [ "ctrl-backspace" ];
          "alt_l-a" = [
            "ctrl-a"
            { set_mode = "post_select_all"; }
          ];
          "alt_l-b" = "ctrl-b";
          "alt_l-c" = "ctrl-c";
          "alt_l-d" = "ctrl-d";
          "alt_l-e" = "ctrl-e";
          "alt_l-f" = "ctrl-f";
          "alt_l-m" = "ctrl-m";
          "alt_l-n" = "ctrl-n";
          "alt_l-o" = "ctrl-o";
          "alt_l-p" = "ctrl-p";
          "alt_l-r" = "ctrl-r";
          "alt_l-t" = "ctrl-t";
          "alt_l-v" = "ctrl-v";
          "alt_l-w" = "ctrl-w";
          "alt_l-x" = "ctrl-x";
          "alt_l-y" = "ctrl-y";
          "alt_l-z" = "ctrl-z";
          "alt_l-i" = "ctrl-i";
        };
      }
    ];
  };
in
{
  flake.nixosModules.xremap =
    { pkgs, lib, ... }:
    let
      niriSocketStarter = pkgs.writeShellScript "xremap-niri-starter" ''
        for i in {1..30}; do
          [ -S "$XDG_RUNTIME_DIR"/niri.wayland-*.sock ] && break
          sleep 0.5
        done

        SOCK=$(ls -1 "$XDG_RUNTIME_DIR"/niri.wayland-*.sock 2>/dev/null | head -n1)

        if [ -n "$SOCK" ]; then
          systemctl --user set-environment NIRI_SOCKET="$SOCK"
          systemctl --user start xremap
        fi
      '';
    in
    {
      users.users.and-rs.extraGroups = [ "input" ];

      services.xremap = {
        watch = true;
        enable = true;
        withNiri = true;
        userName = "and-rs";
        serviceMode = "user";
        config = xremapConfig;
      };

      systemd.user.services.xremap-niri-starter = {
        description = "Start xremap after Niri with NIRI_SOCKET";
        after = [ "graphical-session.target" ];
        wantedBy = [ "graphical-session.target" ];
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = false;
          TimeoutStartSec = "20s";
          ExecStart = "${niriSocketStarter}";
        };
      };

      systemd.user.services.xremap = {
        wantedBy = lib.mkForce [ ];
        serviceConfig = {
          Restart = "on-failure";
          RestartSec = "2s";
        };
      };
    };

  flake.modules.home.xremap =
    {
      pkgs,
      lib,
      isLinux,
      ...
    }:
    let
      yaml = pkgs.formats.yaml { };
      xremapLauncher = pkgs.writeShellScript "xremap-niri" ''
        set -eu

        user_name="''${SUDO_USER:-''${USER:-}}"
        if [ -z "$user_name" ]; then
          echo "xremap-niri: could not determine target user" >&2
          exit 1
        fi

        user_home="$(getent passwd "$user_name" | cut -d: -f6)"
        if [ -z "$user_home" ]; then
          echo "xremap-niri: could not resolve home for $user_name" >&2
          exit 1
        fi

        config_home="''${XDG_CONFIG_HOME:-$user_home/.config}"
        log_file="/tmp/xremap-niri-$user_name.log"
        pid_file="/tmp/xremap-niri-$user_name.pid"

        if [ -f "$pid_file" ]; then
          existing_pid="$(cat "$pid_file" 2>/dev/null || true)"
          if [ -n "$existing_pid" ] && kill -0 "$existing_pid" 2>/dev/null; then
            exit 0
          fi
          rm -f "$pid_file"
        fi

        rm -f "$log_file.1"
        if [ -f "$log_file" ]; then
          mv "$log_file" "$log_file.1"
        fi

        nohup ${pkgs.xremap}/bin/xremap --watch=config,device "$config_home/xremap/config.yaml" \
          >"$log_file" 2>&1 </dev/null &
        echo "$!" >"$pid_file"
      '';
    in
    lib.mkIf isLinux {
      xdgConfig."xremap/config.yaml" = yaml.generate "xremap-config.yaml" xremapConfig;
      # Keep ~/.local/bin/xremap-niri path so sudoers and niri startup work unchanged.
      homeFiles.".local/bin/xremap-niri" = xremapLauncher;
    };
}
