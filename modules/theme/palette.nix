let
  settings = builtins.fromTOML (builtins.readFile ./palettes.toml);
  palette =
    settings.palettes.${settings.theme}
      or (throw "Unknown theme '${settings.theme}' in modules/theme/palettes.toml");
in
{
  nixed = {
    inherit palette;
    theme = settings.theme;
    paletteScript = ./palette.nu;
  };
}
