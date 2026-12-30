<div align="center">

# nixed

Dendritic Nix flake (`flake-parts` + `import-tree`) for **NixOS** and **nix-darwin**, with a Hjem-first home layer and a single shared palette.

<img src="assets/showcase.png" alt="Niri desktop running Amane, Alacritty, and Dainemo" width="100%" />

</div>

## Hosts

| Host      | System                                        | Home layer        | Switch                |
| :-------- | :-------------------------------------------- | :---------------- | :-------------------- |
| `default` | NixOS (`x86_64-linux`, CachyOS kernel, Niri)  | Hjem (NixOS)      | `just nixos-switch`   |
| `M1`      | macOS (`aarch64-darwin`, `nix-darwin`, Yabai) | Hjem (nix-darwin) | `just darwin-switch`  |
| `amadeus` | Ubuntu (`x86_64-linux`, Niri + `nixGL`)       | Hjem standalone   | `just amadeus-switch` |

## Layout

| Path       | Contents                                                                                                    |
| :--------- | :---------------------------------------------------------------------------------------------------------- |
| `modules/` | Auto-imported `flake-parts` modules (`hosts/`, `theme/`, `packages/`, `flake/`, and `flake.modules.home.*`) |
| `apps/`    | First-party apps and tooling (`amane`, `browser`, `opencode`, `rofi`)                                       |
| `infra/`   | AWS build/cache infrastructure                                                                              |
| `secrets/` | `agenix`-encrypted secrets and private font archives                                                        |
| `assets/`  | Wallpapers, showcase screenshot, ASCII art, hotkeys, and notes                                              |

## Common commands

```sh
just fmt              # Format the whole repo via treefmt
just opencode-check   # Lint, typecheck, knip, and test apps/opencode
just browser-check    # Validate, lint, typecheck, and test apps/browser
just amadeus-switch   # Rebuild and switch Amadeus packages + Hjem dotfiles
```
