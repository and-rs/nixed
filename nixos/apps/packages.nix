{
  config,
  lib,
  pkgs,
  ...
}:
let
  discordVencord = pkgs.vencord.overrideAttrs (oldAttrs: {
    postPatch = (oldAttrs.postPatch or "") + ''
      # Electron 43+ rounds frameless Linux windows by default.
      substituteInPlace src/main/patcher.ts \
        --replace-fail 'if (nativeTitleBar) {' \
          $'options.roundedCorners = false;\n\n            if (nativeTitleBar) {'
    '';
  });

  apps = with pkgs; [
    helium-browser
    qbittorrent
    firefox
    eden

    prismlauncher
    picocrypt-cli
    showmethekey
    keepassxc
    localsend
    oversteer
    obsidian
    (discord.override {
      withVencord = true;
      vencord = discordVencord;
    })
    zathura
    spotify
  ];

  system = with pkgs; [
    amane
    (import ../../common/amane_dev.nix { inherit pkgs; })
    mold
    inotify-tools
    brightnessctl
    appimage-run
    home-manager
    pwvucontrol
    efibootmgr
    alsa-utils
    libnotify
    playerctl
    powertop
    thermald
    pciutils
    nftables
    imv
    parted
    sbctl
    satty
    xrdb
    mpv
    dig
  ];

  codecs = with pkgs; [
    openh264
    ffmpeg
    x264
  ];
in
{
  programs.obs-studio = lib.mkIf config.nixed.features.obs.enable {
    enable = true;
    package = pkgs.obs-studio.override {
      cudaSupport = true;
    };
    plugins = [
      pkgs.obs-studio-plugins.wlrobs
      pkgs.obs-studio-plugins.obs-gstreamer
      pkgs.obs-studio-plugins.obs-vkcapture
      pkgs.obs-studio-plugins.obs-pipewire-audio-capture
      pkgs.obs-backgroundremoval
    ];
  };

  environment.systemPackages = apps ++ codecs ++ system;
}
