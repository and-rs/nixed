{
  pkgs,
  palette,
  paletteScript,
}:
let
  inherit (pkgs) lib;
  base = pkgs.writeText "amane-theme-base.json" (
    builtins.toJSON {
      inherit (palette) bg fg;
      accent = palette.blue;
      success = palette.green;
      destructive = palette.red;
      font = "Inter";
      transition_effect = "soft_value";
      transition_duration_ms = 300;
      transition_opacity = 0.5;
      radius = {
        small = 4;
        normal = 8;
        large = 16;
      };
    }
  );
in
pkgs.runCommand "amane-theme.json"
  {
    nativeBuildInputs = [
      pkgs.nushell
      pkgs.jq
    ];
  }
  ''
    set -o pipefail
    nu --no-config-file ${paletteScript} surfaces \
      ${lib.escapeShellArg palette.bg} ${lib.escapeShellArg palette.blue} \
      | jq --slurpfile base ${base} '$base[0] + {surface1, surface2, surface3, surface4}' > "$out"
  ''
