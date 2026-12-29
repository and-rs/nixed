{ pkgs, inputs }:
with pkgs;
[
  inputs.agenix.packages.${stdenv.hostPlatform.system}.default
  inputs.revdiff.packages.${stdenv.hostPlatform.system}.default
  (callPackage "${inputs.direnv-instant}/default.nix" { })
  (callPackage ../../apps/browser/browser-theme { })
  antigravity-cli
  bob-nvim
  exercism

  fzf
  dainemo
  direnv
  zoxide
  alacritty
  oh-my-posh

  ocamlformat
  ocamlPackages.lsp
  ocamlPackages.utop

  pandoc
  nushell
  carapace

  age
  grit
  sqlite
  sqldiff

  fastfetch
  worktrunk
  hyperfine
  cbonsai
  cmatrix
  ripgrep
  slides
  tokei
  unzip
  delta
  p7zip
  yazi
  btop
  wget
  ncdu
  nmap
  git
  watchexec
  eza
  fd
  gh
  jq
  fx
]
