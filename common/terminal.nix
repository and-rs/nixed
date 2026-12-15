{ pkgs, inputs }:
with pkgs;
[
  inputs.agenix.packages.${stdenv.hostPlatform.system}.default
  inputs.revdiff.packages.${stdenv.hostPlatform.system}.default
  (callPackage "${inputs.direnv-instant}/default.nix" { })
  (callPackage ../browser/browser-theme { })
  antigravity-cli
  bob-nvim
  kakoune
  chezmoi

  fzf
  tmux
  zellij
  alacritty
  direnv
  zoxide
  oh-my-posh

  ocamlformat
  ocamlPackages.lsp
  ocamlPackages.utop

  pandoc
  nushell
  topiary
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
  dotbot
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
  eza
  fd
  gh
  jq
  fx
]
