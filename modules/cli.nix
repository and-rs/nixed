{ ... }:
{
  flake.modules.home.cli =
    {
      pkgs,
      lib,
      isDarwin,
      isLinux,
      homeDir,
      ...
    }:
    {
      homeFiles = {
        ".lesskey" = pkgs.writeText "lesskey" ''
          #command
          H left-scroll
          L right-scroll
        '';
      }
      // lib.optionalAttrs isDarwin {
        ".cargo/config.toml" = pkgs.writeText "cargo-config.toml" ''
          [target.x86_64-apple-darwin]
          rustflags = [
            "-C", "link-arg=-undefined",
            "-C", "link-arg=dynamic_lookup",
          ]

          [target.aarch64-apple-darwin]
          rustflags = [
            "-C", "link-arg=-undefined",
            "-C", "link-arg=dynamic_lookup",
          ]
        '';
      };

      xdgConfig = {
        "direnv/direnv.toml" = pkgs.writeText "direnv.toml" ''
          [global]
          warn_timeout = "0"
          log_format = "direnv: %s"
          log_filter = "status|error"
        '';
        "fastfetch/config.jsonc" = ./_cli/fastfetch/config.jsonc;
        "fastfetch/spider2.txt" = ./_cli/fastfetch/spider2.txt;
        "neovide/config.toml" = pkgs.writeText "neovide.toml" ''
          fork = true

          [box-drawing]
          mode = "native"
        '';
        "topiary/languages.ncl" = pkgs.writeText "topiary-languages.ncl" ''
          {
            languages = {
              nu = {
                extensions = ["nu"],
                grammar.source.git = {
                  git = "https://github.com/nushell/tree-sitter-nu.git",
                  rev = "f4793e3809bb84e78dee260b47085d8203a58d88",
                },
              },
            },
          }
        '';
        "topiary/queries/nu.scm" = ./_cli/topiary/nu.scm;
        "worktrunk/config.toml" = pkgs.writeText "worktrunk.toml" ''
          worktree-path = "~/Worktrees/{{ repo }}/{{ branch | sanitize }}"
          skip-shell-integration-prompt = true
          skip-commit-generation-prompt = true
        '';
      }
      // lib.optionalAttrs isLinux {
        "bob/config.toml" = pkgs.writeText "bob-config.toml" ''
          downloads_location = "${homeDir}/.local/share/bob"
          installation_location = "${homeDir}/.local/share/bob/nvim-bin"
          add_neovim_binary_to_path = false
        '';
        "imv/config" = pkgs.writeText "imv-config" ''
          [binds]
          n = next
          p = prev
        '';
      };
    };
}
