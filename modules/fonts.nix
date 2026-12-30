{ config, ... }:
let
  inherit (config.nixed) fonts;
  fontPackages =
    pkgs: with pkgs; [
      inter
      recursive
      monaspace
      kode-mono
      (google-fonts.override { fonts = [ "Spline Sans Mono" ]; })
      maple-mono.truetype-autohint
      phosphor-icons
    ];
in
{
  nixed.fontPackages = fontPackages;

  flake.modules.home.fonts =
    {
      pkgs,
      lib,
      isLinux,
      ...
    }:
    lib.mkIf isLinux {
      xdgConfig."fontconfig/fonts.conf" = pkgs.writeText "fonts.conf" ''
        <?xml version="1.0"?>
        <!DOCTYPE fontconfig SYSTEM "fonts.dtd">
        <fontconfig>
          <dir>/nix/var/nix/profiles/default/share/fonts</dir>
          <match target="pattern">
            <test name="prgname">
              <string>alacritty</string>
            </test>
            <!-- Insert after the requested family, leaving the generic monospace default alone. -->
            <test qual="first" name="family" compare="not_eq">
              <string>monospace</string>
            </test>
            <edit name="family" mode="append" binding="strong">
              <string>Monaspace Neon NF</string>
              <string>Maple Mono</string>
            </edit>
          </match>
          <match target="pattern">
            <test name="prgname">
              <string>alacritty</string>
            </test>
            <test qual="first" name="family">
              <string>OCR-X Terminal</string>
            </test>
            <edit name="family" mode="append" binding="strong">
              <string>Monaspace Krypton Frozen</string>
            </edit>
          </match>
          <match target="pattern">
            <test name="family">
              <string>sans-serif</string>
            </test>
            <edit name="family" mode="assign" binding="strong">
              <string>${fonts.ui}</string>
            </edit>
          </match>
          <match target="pattern">
            <test name="family">
              <string>serif</string>
            </test>
            <edit name="family" mode="assign" binding="strong">
              <string>${fonts.ui}</string>
            </edit>
          </match>
          <match target="pattern">
            <test name="family">
              <string>system-ui</string>
            </test>
            <edit name="family" mode="assign" binding="strong">
              <string>${fonts.ui}</string>
            </edit>
          </match>
          <alias binding="strong">
            <family>Spline Sans Mono</family>
            <accept>
              <family>Monaspace Neon NF</family>
              <family>Maple Mono</family>
            </accept>
          </alias>
          <alias binding="strong">
            <family>Kode Mono</family>
            <accept>
              <family>Monaspace Krypton NF</family>
              <family>Maple Mono</family>
            </accept>
          </alias>
          <match target="font">
            <edit name="antialias" mode="assign">
              <bool>true</bool>
            </edit>
            <edit name="hinting" mode="assign">
              <bool>false</bool>
            </edit>
            <edit name="hintstyle" mode="assign">
              <const>hintnone</const>
            </edit>
            <edit name="rgba" mode="assign">
              <const>none</const>
            </edit>
            <edit name="embeddedbitmap" mode="assign">
              <bool>false</bool>
            </edit>
          </match>
        </fontconfig>
      '';
    };

  nixed.mkAmadeusFontSync =
    pkgs:
    pkgs.writeShellApplication {
      name = "amadeus-sync-fonts";
      text = ''
        command -v gsettings >/dev/null 2>&1 || exit 0
        gsettings set org.gnome.desktop.interface font-name '${fonts.ui} ${toString fonts.uiSize}'
        gsettings set org.gnome.desktop.interface document-font-name '${fonts.ui} ${toString fonts.uiSize}'
        gsettings set org.gnome.desktop.interface monospace-font-name '${fonts.mono} ${toString fonts.monoSize}'
        gsettings set org.gnome.desktop.interface font-antialiasing 'grayscale'
        gsettings set org.gnome.desktop.interface font-hinting 'none'
        gsettings set org.gnome.desktop.interface font-rgba-order 'rgb'
      '';
    };
}
