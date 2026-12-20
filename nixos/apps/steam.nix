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
      pkgs.mangohud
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
      exec "''${wrappers[@]}" "$@" "''${game_args[@]}"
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
