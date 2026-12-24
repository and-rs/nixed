{
  config,
  lib,
  pkgs,
  ...
}:
let
  brawlhallaFps = 165;
  brawlhallaFlags = [ ];

  dxvkConfig = pkgs.writeText "brawlhalla-dxvk.conf" ''
    dxgi.maxFrameLatency = 1
    d3d9.maxFrameLatency = 1
  '';

  brawlhallaProfile = pkgs.writeShellApplication {
    name = "brawlhalla-profile";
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
      Usage: brawlhalla-profile [options] [--] COMMAND [ARGS...]
      Steam: /run/current-system/sw/bin/brawlhalla-profile [options] %command%

        --triplebuffer     Pass Brawlhalla's -triplebuffer option
        --wined3d          Use WineD3D (OpenGL) instead of DXVK
        --wayland          Request native Wayland (GE-Proton or CachyOS Proton)
        --dxvk-low-latency Limit the DXVK frame queue to one frame
        --gamemode         Run with GameMode
        --mangohud         Show FPS and frame times using MangoHud
      Requires niri VRR on the internal display.
      EOF
      }

      set -- ${lib.escapeShellArgs brawlhallaFlags} "$@"
      game_args=(-setfps ${toString brawlhallaFps})
      wrappers=()
      use_gamemode=false
      use_mangohud=false
      tune_dxvk=false

      while (($#)); do
        case "$1" in
          --triplebuffer) game_args+=(-triplebuffer) ;;
          --wined3d) export PROTON_USE_WINED3D=1 ;;
          --wayland) export PROTON_ENABLE_WAYLAND=1 ;;
          --dxvk-low-latency) tune_dxvk=true ;;
          --gamemode) use_gamemode=true ;;
          --mangohud) use_mangohud=true ;;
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

      output=eDP-1
      if [[ -z ''${NIRI_SOCKET:-} || -z ''${XDG_RUNTIME_DIR:-} ]]; then
        echo 'Brawlhalla requires a niri session for VRR.' >&2
        exit 1
      fi
      exec 9>"$XDG_RUNTIME_DIR/brawlhalla-vrr.lock"
      if ! flock -n 9; then
        echo 'Another Brawlhalla launch is managing VRR.' >&2
        exit 1
      fi
      if ! outputs=$(niri msg --json outputs) ||
        ! jq -e --arg output "$output" '.[$output].vrr_supported' <<< "$outputs" >/dev/null; then
        echo "Brawlhalla requires a VRR-capable niri output ($output)." >&2
        exit 1
      fi
      if ! jq -e --arg output "$output" '.[$output].vrr_enabled' <<< "$outputs" >/dev/null; then
        niri msg output "$output" vrr on
        trap 'niri msg output "$output" vrr off || true' EXIT
      fi

      stop_game() {
        kill -TERM "$game_pid" 2>/dev/null || true
        wait "$game_pid" || true
        exit "$1"
      }

      "''${wrappers[@]}" "$@" "''${game_args[@]}" 9>&- <&0 &
      game_pid=$!
      trap 'stop_game 130' INT
      trap 'stop_game 143' TERM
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
    brawlhallaProfile
    pkgs.mangohud
  ];
}
