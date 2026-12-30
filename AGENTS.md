- Format repository files with `nix fmt` (or `just fmt`), centralized via `modules/flake/treefmt.nix`.
- Do not create additional README files unless the user explicitly asks for one.
- `just opencode-check` must pass before every commit that touches `apps/opencode/`; follow the configured Biome rules, do not weaken them to pass checks, and do not use ternaries.
- Keep native plugins in `apps/rofi/` free of embedded build-machine paths and unnecessary RPATH/RUNPATH entries, prune unused linked dependencies, and verify rebuilt binaries and plugin loading; keep `libtabmemory.so` free of a `libstdc++` dependency.
- Amane (`apps/amane/`) is the supported shell.
- Never recommend forking dependencies. The ongoing maintenance cost outweighs the convenience; prefer existing APIs or changes accepted upstream.
- Never use emdashes in dotfiles or configs.
- Use underscores instead of hyphens in all file and directory names unless a tool requires a specific name.
- Never hardcode a user's home directory (for example, `/home/x`). Use `$HOME`, `~` where the consumer expands it, or `homeDir` / a runtime home-directory lookup.
- Preserve `xremap-niri` for compatibility with another machine's setup.
- Yazi plugin names must use kebab-case; preserve names such as `smart-enter.yazi`.
- Use cyan, lowercase `<key: action>` labels separated by two spaces for fzf keybinding hints. Use a top-bordered footer (`--footer-border=top`) for stacked previews, and a bottom-bordered header (`--header-border=bottom`, `--color=header:6`) for side-by-side previews.
- Change the `apps/opencode/plugins/go_concise/index.ts` prompt only if live A/B tests with the same inputs show shorter default replies on each OpenCode Go model (HY4, Qwen4 Max, and MiMo 2.6 Pro) while preserving requested detail and formats.
- Standalone Nushell executables live in `modules/_nushell/execs/` as `&<name>` (for example, `&ai_git_status`) and are invoked from Nushell as `&<name>`. Before declaring an external command missing, inspect `modules/_nushell/execs/`.
- Keep every tool, helper, and flake input required by repo workflows (`just fmt`, `just amadeus-switch`, etc.) inside the active host profile so `just gc` never drops them and forces re-fetches. Define each package or GC-root once in a single shared source of truth instead of duplicating packages or plumbing across hosts.

## Bash style

- Follow the [Google Shell Style Guide](https://google.github.io/styleguide/shellguide.html). Run `just fmt` to format and check standalone `.sh` and `.bash` files (`shfmt`, ShellCheck, and ast-grep via `treefmt`). `#!/usr/bin/env bash` is allowed for Nix portability; `eval`, `alias`, and `unalias` are banned in scripts.
- Use tabs for Bash indentation as an exception to Google's two-space rule. shfmt enforces this formatting.
- ast-grep enforces syntax and common structural rules in `./rules.yml`; ShellCheck handles quoting, expansions, and detectable status-handling mistakes. Document the reason for any narrow lint exception.
- Review what tools cannot judge reliably: whether Bash is still the right language (especially beyond 100 lines), 80-column wrapping with exceptions for indivisible literals, helpful file and function comments, local state and top-level constants, appropriate builtins, stderr for diagnostics, and meaningful handling of command failures. Source libraries from non-executable `.sh` files; never give scripts setuid or setgid permissions.
