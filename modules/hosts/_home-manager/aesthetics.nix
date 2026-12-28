{ pkgs, ... }:
{
  home.packages = with pkgs; [
    nerd-fonts.symbols-only
    material-symbols

    # ui fonts
    recursive

    papirus-icon-theme
    papirus-folders

    mactahoe-gtk-theme
  ];

  xresources.extraConfig = "Xft.dpi: 196";
  gtk.gtk4.theme = null;
  gtk = {
    enable = true;
    font = {
      name = "SF Pro";
      size = 10;
    };
    iconTheme = {
      name = "Papirus-Dark";
    };
  };

  qt = {
    enable = true;
  };
}
