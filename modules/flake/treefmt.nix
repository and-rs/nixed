{ inputs, ... }:
{
  imports = [ inputs.treefmt-nix.flakeModule ];

  perSystem =
    { pkgs, lib, ... }:
    {
      treefmt = {
        projectRootFile = "flake.nix";
        # Rust formatting uses the active rustup toolchain outside the Nix sandbox.
        flakeCheck = false;

        programs = {
          nixfmt.enable = true;
          rustfmt = {
            enable = true;
            package = pkgs.rustup;
          };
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
          shfmt = {
            enable = true;
            indent_size = 0;
          };
          shellcheck = {
            enable = true;
            priority = 1;
            includes = [
              "*.sh"
              "*.bash"
            ];
            extra-checks = [
              "avoid-nullary-conditions"
              "check-extra-masked-returns"
              "check-set-e-suppressed"
              "deprecate-which"
              "quote-safe-variables"
              "require-double-brackets"
              "require-variable-braces"
            ];
          };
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

          formatter.shellcheck.options = lib.mkBefore [ "--norc" ];

          formatter.ast-grep = {
            command = lib.getExe pkgs.ast-grep;
            options = [
              "scan"
              "--rule"
              "${../../tools/shell_style/rules.yml}"
              "--"
            ];
            includes = [
              "*.sh"
              "*.bash"
            ];
            priority = 1;
          };

          formatter.nufmt = {
            command = lib.getExe pkgs.nufmt;
            options = [
              "--config"
              "${../../nufmt.nuon}"
            ];
            includes = [ "*.nu" ];
          };
        };
      };
    };
}
