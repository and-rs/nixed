{
  config,
  pkgs,
  ...
}:
let
  dxvkConfig = pkgs.writeText "steam-tune-dxvk.conf" ''
    dxgi.maxFrameLatency = 1
    d3d9.maxFrameLatency = 1
  '';

  steamTune = pkgs.writeShellApplication {
    name = "steam-tune";
    runtimeInputs = [
      config.programs.gamemode.package
      pkgs.jq
      pkgs.mangohud
      pkgs.niri
      pkgs.util-linux
    ];
    text = ''
      usage() {
        cat <<'EOF'
      Usage: steam-tune [options] [--] COMMAND [ARGS...]
      Steam: /run/current-system/sw/bin/steam-tune [options] -- %command% [GAME_ARGS...]

        --wined3d          Use WineD3D (OpenGL) instead of DXVK
        --wayland          Request native Wayland (GE-Proton or CachyOS Proton)
        --dxvk-low-latency Limit the DXVK frame queue to one frame
        --gamemode         Run with GameMode
        --mangohud         Show FPS and frame times using MangoHud
        --vrr[=OUTPUT]     Enable niri VRR for this launch (default output: eDP-1)
      EOF
      }

      wrappers=()
      use_gamemode=false
      use_mangohud=false
      tune_dxvk=false
      output=

      while (($#)); do
        case "$1" in
          --wined3d) export PROTON_USE_WINED3D=1 ;;
          --wayland) export PROTON_ENABLE_WAYLAND=1 ;;
          --dxvk-low-latency) tune_dxvk=true ;;
          --gamemode) use_gamemode=true ;;
          --mangohud) use_mangohud=true ;;
          --vrr) output=eDP-1 ;;
          --vrr=) echo '--vrr= requires an output name.' >&2; exit 2 ;;
          --vrr=*) output="''${1#*=}" ;;
          --help) usage; exit 0 ;;
          --) shift; break ;;
          -*) printf 'Unknown option: %s\n' "$1" >&2; exit 2 ;;
          *) break ;;
        esac
        shift
      done

      if (($# == 0)); then
        usage >&2
        exit 2
      fi

      if "$tune_dxvk"; then
        if [[ ''${PROTON_USE_WINED3D:-0} == 1 ]]; then
          echo '--dxvk-low-latency requires DXVK and cannot be used with WineD3D.' >&2
          exit 2
        fi
        export DXVK_CONFIG_FILE=${dxvkConfig}
      fi

      if "$use_gamemode"; then wrappers+=(gamemoderun); fi
      if "$use_mangohud"; then wrappers+=(mangohud); fi

      if [[ -z "$output" ]]; then
        exec "''${wrappers[@]}" "$@"
      fi

      if [[ -z ''${NIRI_SOCKET:-} || -z ''${XDG_RUNTIME_DIR:-} ]]; then
        echo '--vrr requires a niri session.' >&2
        exit 1
      fi
      exec 9>"$XDG_RUNTIME_DIR/steam-tune-vrr.lock"
      if ! flock -n 9; then
        echo 'Another steam-tune launch is managing VRR.' >&2
        exit 1
      fi
      if ! outputs=$(niri msg --json outputs) ||
        ! jq -e --arg output "$output" '.[$output].vrr_supported' <<< "$outputs" >/dev/null; then
        echo "--vrr requires a VRR-capable niri output ($output)." >&2
        exit 1
      fi

      game_pid=
      stop_game() {
        if [[ -n "$game_pid" ]]; then
          kill -TERM "$game_pid" 2>/dev/null || true
          wait "$game_pid" || true
        fi
        exit "$1"
      }
      trap 'stop_game 130' INT
      trap 'stop_game 143' TERM

      if ! jq -e --arg output "$output" '.[$output].vrr_enabled' <<< "$outputs" >/dev/null; then
        trap 'niri msg output "$output" vrr off || true' EXIT
        niri msg output "$output" vrr on
      fi

      "''${wrappers[@]}" "$@" 9>&- <&0 &
      game_pid=$!
      wait "$game_pid"
    '';
  };
in
{
  programs.steam = {
    enable = true;
    remotePlay.openFirewall = true;
    dedicatedServer.openFirewall = true;
    localNetworkGameTransfers.openFirewall = true;
    extraCompatPackages = with pkgs; [
      proton-ge-bin
      proton-cachyos-bin
    ];
    extraPackages = [ pkgs.mangohud ];
  };

  programs.gamemode.enable = true;
  environment.systemPackages = [
    steamTune
    pkgs.mangohud
  ];
}
