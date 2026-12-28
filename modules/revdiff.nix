{ ... }:
{
  flake.modules.home.revdiff =
    {
      pkgs,
      lib,
      palette,
      paletteScript,
      theme,
      ...
    }:
    let
      revdiffTheme =
        pkgs.runCommand "revdiff-current-theme"
          {
            nativeBuildInputs = [
              pkgs.nushell
              pkgs.jq
            ];
          }
          ''
            set -o pipefail
            diffs="$(nu --no-config-file ${paletteScript} diff-backgrounds \
              ${lib.escapeShellArg palette.bg} \
              ${lib.escapeShellArg palette.red} \
              ${lib.escapeShellArg palette.green})"
            red_bg="$(jq -er '.diff_red_bg' <<< "$diffs")"
            green_bg="$(jq -er '.diff_green_bg' <<< "$diffs")"

            cat > "$out" <<EOF
            # name: current
            # description: Shared terminal palette (${theme})

            chroma-style = bw
            color-accent = ${palette.blue}
            color-border = ${palette.selection}
            color-normal = ${palette.fg}
            color-muted = ${palette.bright_black}
            color-selected-fg = ${palette.fg}
            color-selected-bg = ${palette.selection}
            color-annotation = ${palette.yellow}
            color-cursor-fg = ${palette.cursor}
            color-add-fg = ${palette.green}
            color-add-bg = $green_bg
            color-remove-fg = ${palette.red}
            color-remove-bg = $red_bg
            color-modify-fg = ${palette.yellow}
            color-modify-bg = ${palette.selection}
            color-tree-bg = ${palette.bg}
            color-diff-bg = ${palette.bg}
            color-status-fg = ${palette.fg}
            color-status-bg = ${palette.black}
            color-search-fg = ${palette.bg}
            color-search-bg = ${palette.blue}
            EOF
          '';
    in
    {
      xdgConfig = {
        "revdiff/config" = pkgs.writeText "revdiff-config" "theme = current\n";
        "revdiff/keybindings" = pkgs.writeText "revdiff-keybindings" ''
          map H scroll_left
          map L scroll_right
          map g home
          map G end
        '';
        "revdiff/themes/current" = revdiffTheme;
      };
    };
}
