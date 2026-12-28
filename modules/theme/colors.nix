{ ... }:
{
  flake.modules.home.colors =
    {
      pkgs,
      lib,
      palette,
      paletteScript,
      ...
    }:
    let
      paletteJson = pkgs.writeText "palette.json" (builtins.toJSON palette);
      generated =
        pkgs.runCommand "colors-current"
          {
            nativeBuildInputs = [
              pkgs.nushell
              pkgs.jq
            ];
          }
          ''
            set -o pipefail
            mkdir -p "$out"
            surfaces="$(nu --no-config-file ${paletteScript} surfaces \
              ${lib.escapeShellArg palette.bg} \
              ${lib.escapeShellArg palette.blue})"

            jq -n --slurpfile base ${paletteJson} --argjson surfaces "$surfaces" \
              '$base[0] * $surfaces' > "$out/current.json"

            jq -r '
              def kv($k): "  \($k) = \"\(.[$k])\",";
              [
                "return {",
                kv("fg"),
                kv("yellow"),
                kv("cyan"),
                kv("surface0"),
                kv("surface1"),
                kv("surface2"),
                kv("surface3"),
                kv("surface4"),
                kv("surface5"),
                kv("bg"),
                kv("cursor"),
                kv("cursor_text"),
                kv("selection"),
                kv("black"),
                kv("red"),
                kv("green"),
                kv("blue"),
                kv("magenta"),
                kv("white"),
                kv("bright_black"),
                "}"
              ] | join("\n")
            ' "$out/current.json" > "$out/current.lua"
          '';
    in
    {
      xdgConfig = {
        "colors/current.json" = "${generated}/current.json";
        "colors/current.lua" = "${generated}/current.lua";
      };
    };
}
