{
  pkgs,
  fonts,
  fontPackages,
  ...
}:
{
  fonts = {
    packages =
      fontPackages pkgs
      ++ (with pkgs; [
        adwaita-fonts
      ]);
    fontconfig = {
      enable = true;
      antialias = true;
      subpixel.lcdfilter = "none";
      hinting = {
        enable = false;
        autohint = false;
        style = "none";
      };
      defaultFonts = {
        monospace = [ fonts.mono ];
        sansSerif = [ fonts.ui ];
        serif = [ fonts.ui ];
      };
    };
  };
}
