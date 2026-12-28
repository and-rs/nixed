{ inputs, ... }:
{
  imports = [ inputs.treefmt-nix.flakeModule ];

  perSystem =
    { pkgs, lib, ... }:
    {
      treefmt = {
        projectRootFile = "flake.nix";

        programs = {
          nixfmt.enable = true;
          rustfmt.enable = true;
          clang-format.enable = true;
          biome = {
            enable = true;
            formatCommand = "format";
            excludes = [ "apps/opencode/opencode.jsonc" ];
            settings.formatter = {
              enabled = true;
              indentStyle = "space";
              indentWidth = 2;
            };
          };
          shfmt.enable = true;
          ruff-format.enable = true;
          taplo.enable = true;
          terraform = {
            enable = true;
            package = pkgs.opentofu;
          };
          stylua.enable = true;
          yamlfmt.enable = true;
          prettier = {
            enable = true;
            includes = [
              "*.md"
              "*.html"
            ];
          };
        };

        settings = {
          global.excludes = [
            "*.age"
            "*.lock"
            "**/node_modules/**"
            "assets/aoe2_hotkeys/**"
            "assets/ascii/**"
            "assets/wallpapers/**"
          ];

          formatter.nufmt = {
            command = lib.getExe pkgs.nufmt;
            options = [
              "--config"
              (toString ../../nufmt.nuon)
            ];
            includes = [ "*.nu" ];
          };
        };
      };
    };
}
