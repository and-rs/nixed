{ pkgs, ... }:
let
  cursorTheme = "posys_cursor_black_scalable";
  cursorSize = 20;
  gtkFont = "SF Pro 10";
  iconTheme = "Papirus-Dark";

  posysCursor = pkgs.runCommand "posys-cursor-black-scalable" { } ''
    mkdir -p "$out/share/icons"
    ln -s ${
      pkgs.fetchzip {
        url = "https://github.com/Morxemplum/posys-cursor-scalable/releases/download/v1.3/plasma_black_v1.3.tar.gz";
        sha256 = "14hhsjai1hiwdpg9ilmwrisj88kc78101vh18sx7gx98j86iw04r";
      }
    } "$out/share/icons/${cursorTheme}"
  '';

  cursorIndexTheme = pkgs.writeText "cursor-index.theme" ''
    [Icon Theme]
    Name=Default
    Comment=Default Cursor Theme
    Inherits=${cursorTheme}
  '';

  gtkSettingsIni = pkgs.writeText "gtk-settings.ini" ''
    [Settings]
    gtk-cursor-theme-name=${cursorTheme}
    gtk-cursor-theme-size=${toString cursorSize}
    gtk-font-name=${gtkFont}
    gtk-icon-theme-name=${iconTheme}
  '';

  gtk2Rc = pkgs.writeText "gtkrc-2.0" ''
    gtk-cursor-theme-name="${cursorTheme}"
    gtk-cursor-theme-size=${toString cursorSize}
    gtk-font-name="${gtkFont}"
    gtk-icon-theme-name="${iconTheme}"
  '';
in
{
  qt.enable = true;

  environment.sessionVariables = {
    XCURSOR_THEME = cursorTheme;
    XCURSOR_SIZE = toString cursorSize;
  };

  environment.systemPackages = with pkgs; [
    nerd-fonts.symbols-only
    material-symbols

    papirus-icon-theme
    papirus-folders

    mactahoe-gtk-theme
    apple-cursor
    posysCursor
  ];

  programs.dconf.profiles.user.databases = [
    {
      settings."org/gnome/desktop/interface" = {
        cursor-theme = cursorTheme;
        cursor-size = pkgs.lib.gvariant.mkInt32 cursorSize;
        font-name = gtkFont;
        icon-theme = iconTheme;
      };
    }
  ];

  hjem.users.and-rs = {
    files = {
      ".Xresources".text = "Xft.dpi: 196\n";
      ".gtkrc-2.0".source = gtk2Rc;
      ".icons/default/index.theme".source = cursorIndexTheme;
      ".icons/${cursorTheme}".source = "${posysCursor}/share/icons/${cursorTheme}";
    };

    xdg = {
      config.files = {
        "gtk-3.0/settings.ini".source = gtkSettingsIni;
        "gtk-4.0/settings.ini".source = gtkSettingsIni;
      };
      data.files = {
        "icons/default/index.theme".source = cursorIndexTheme;
        "icons/${cursorTheme}".source = "${posysCursor}/share/icons/${cursorTheme}";
      };
    };
  };
}
