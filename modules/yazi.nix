{ ... }:
{
  flake.modules.home.yazi =
    { ... }:
    {
      xdgConfig = {
        "yazi/init.lua" = ./_yazi/init.lua;
        "yazi/keymap.toml" = ./_yazi/keymap.toml;
        "yazi/package.toml" = ./_yazi/package.toml;
        "yazi/theme.toml" = ./_yazi/theme.toml;
        "yazi/yazi.toml" = ./_yazi/yazi.toml;
        "yazi/plugins/smart-enter.yazi/main.lua" = ./_yazi/plugins/smart-enter.yazi/main.lua;
      };
    };
}
