{ pkgs, ... }:
let
  version = "7.1.25";
  yabai = pkgs.stdenvNoCC.mkDerivation {
    pname = "yabai";
    inherit version;

    src = pkgs.fetchurl {
      url = "https://github.com/asmvik/yabai/releases/download/v${version}/yabai-v${version}.tar.gz";
      hash = "sha256-dvODhBVwv+Hj/STO3ZsaS4BLQ7DznIapUcl9GH/GsbQ=";
    };

    # Keep the release binary's signature for macOS Accessibility.
    dontFixup = true;

    installPhase = ''
      runHook preInstall
      mkdir -p "$out/bin" "$out/share/man/man1"
      install -m755 bin/yabai "$out/bin/yabai"
      install -m644 doc/yabai.1 "$out/share/man/man1/yabai.1"
      runHook postInstall
    '';

    meta.mainProgram = "yabai";
  };
in
{
  fonts = {
    packages = with pkgs; [
      recursive
      monaspace
      kode-mono
      (google-fonts.override { fonts = [ "Spline Sans Mono" ]; })
      maple-mono.truetype-autohint
    ];
  };
  environment.systemPackages = with pkgs; [
    rclone
    ffmpeg
    ncurses
  ];

  services.yabai = {
    enable = true;
    package = yabai;
    enableScriptingAddition = false;
  };

  system.defaults = {
    dock.mru-spaces = false;
    spaces.spans-displays = false;
  };
}
