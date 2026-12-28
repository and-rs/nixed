<div align="center">

# nixed

Dendritic Nix flake (`flake-parts` + `import-tree`) for **NixOS** and **nix-darwin**, with a Hjem-first home layer and a single shared palette.

<p align="center">
  <img height="34" src="https://img.shields.io/badge/NixOS-unstable-7aa2f7?style=for-the-badge&logo=nixos&logoColor=c0caf5&labelColor=1a1b26" alt="NixOS" />
  <img height="34" src="https://img.shields.io/badge/nix--darwin-M1-bb9af7?style=for-the-badge&logo=apple&logoColor=c0caf5&labelColor=1a1b26" alt="nix-darwin" />
  <img height="34" src="https://img.shields.io/badge/Home-Hjem-7dcfff?style=for-the-badge&logo=nixos&logoColor=c0caf5&labelColor=1a1b26" alt="Hjem" />
</p>

<p align="center">
  <img height="34" src="https://img.shields.io/badge/WM-Niri-9ece6a?style=for-the-badge&labelColor=1a1b26" alt="Niri" />
  <img height="34" src="https://img.shields.io/badge/Shell-Amane-7aa2f7?style=for-the-badge&labelColor=1a1b26" alt="Amane" />
  <img height="34" src="https://img.shields.io/badge/Terminal-Alacritty-e0af68?style=for-the-badge&logo=alacritty&logoColor=c0caf5&labelColor=1a1b26" alt="Alacritty" />
  <img height="34" src="https://img.shields.io/badge/Mux-Dainemo-bb9af7?style=for-the-badge&labelColor=1a1b26" alt="Dainemo" />
  <img height="34" src="https://img.shields.io/badge/CLI-Nushell-7dcfff?style=for-the-badge&logo=nushell&logoColor=c0caf5&labelColor=1a1b26" alt="Nushell" />
  <img height="34" src="https://img.shields.io/badge/Theme-Tokyo%20Night-7aa2f7?style=for-the-badge&labelColor=1a1b26" alt="Tokyo Night" />
</p>

<img src="assets/showcase.png" alt="Niri desktop running Amane, Alacritty, and Dainemo" width="100%" />

</div>

## Hosts

| Host      | System                                        | Home layer             | Switch                |
| :-------- | :-------------------------------------------- | :--------------------- | :-------------------- |
| `default` | NixOS (`x86_64-linux`, CachyOS kernel, Niri)  | `home-manager` adapter | `just nixos-switch`   |
| `M1`      | macOS (`aarch64-darwin`, `nix-darwin`, Yabai) | `home-manager` adapter | `just darwin-switch`  |
| `amadeus` | Ubuntu (`x86_64-linux`, Niri + `nixGL`)       | Hjem standalone        | `just amadeus-switch` |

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
