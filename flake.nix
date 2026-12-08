{
  description = "and-rs flake (NixOS + nix-darwin)";

  inputs = {
    obs-rev.url = "github:nixos/nixpkgs/2fc6539b481e1d2569f25f8799236694180c0993";
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    polkitz.url = "github:and-rs/polkitz";
    stable.url = "github:nixos/nixpkgs/nixos-25.11";
    revdiff = {
      url = "github:umputun/revdiff";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    dotfiles = {
      url = "github:and-rs/dotfiles";
      flake = false;
    };
    direnv-instant = {
      url = "github:Mic92/direnv-instant/991706214dfef2a04d915a95f061e58769e5fb05";
      flake = false;
    };
    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    agenix = {
      url = "github:ryantm/agenix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    xremap = {
      url = "github:xremap/nix-flake";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nixgl = {
      url = "github:nix-community/nixGL";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nix-darwin = {
      url = "github:LnL7/nix-darwin";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      self,
      xremap,
      agenix,
      stable,
      nixpkgs,
      nix-darwin,
      nixgl,
      home-manager,
      ...
    }@inputs:
    let
      linuxSystem = "x86_64-linux";
      darwinSystem = "aarch64-darwin";
      amaneSource = /. + builtins.unsafeDiscardStringContext "${inputs.dotfiles}/dot_config/amane";

      packagesOverlayShared = final: prev: {
        polkitz = inputs.polkitz.packages.${final.stdenv.hostPlatform.system}.default;
        tmux = stable.legacyPackages.${final.stdenv.hostPlatform.system}.tmux;
        yt-dlp = stable.legacyPackages.${final.stdenv.hostPlatform.system}.yt-dlp;
        corepack = stable.legacyPackages.${final.stdenv.hostPlatform.system}.corepack;
        bob-nvim = final.callPackage ./common/bob.nix { inherit (prev) bob-nvim; };
        mactahoe-gtk-theme =
          let
            release = "https://raw.githubusercontent.com/vinceliuice/MacTahoe-gtk-theme/2026-09-10/release";
            light = final.fetchurl {
              url = "${release}/MacTahoe-Light-solid.tar.xz";
              hash = "sha256-tz8apoq0V68X3927VzJBdYMw68a19xtDRH0bwjamw4A=";
            };
            dark = final.fetchurl {
              url = "${release}/MacTahoe-Dark-solid.tar.xz";
              hash = "sha256-udXwi1dr+t2smbbMgEIek/Z6t1xu3fJYWHSDwRCgiL4=";
            };
          in
          final.runCommand "mactahoe-gtk-theme-2026-09-10" { } ''
            mkdir -p "$out/share/themes"
            tar -xf ${light} -C "$out/share/themes"
            tar -xf ${dark} -C "$out/share/themes"
          '';
      };

      packagesOverlayNixos = final: prev: {
        amane = import ./common/amane.nix {
          pkgs = final;
          source = amaneSource;
        };
        docker-compose = stable.legacyPackages.${linuxSystem}.docker-compose;
        helium-browser = final.callPackage ./nixos/apps/helium.nix { };
        asusctl = final.callPackage ./nixos/apps/asusctl.nix { };
        obs-backgroundremoval =
          let
            pkgsPinned = import inputs.obs-rev {
              system = final.stdenv.hostPlatform.system;
              config.allowUnfree = true;
            };
          in
          pkgsPinned.callPackage ./nixos/apps/obs-backgroundremoval.nix {
            obs-studio = final.obs-studio.override { cudaSupport = true; };
          };
      };

      amadeusPkgs = import nixpkgs {
        system = linuxSystem;
        config.allowUnfree = true;
        overlays = [
          nixgl.overlay
          packagesOverlayShared
          (final: _prev: {
            amane = import ./common/amane.nix {
              pkgs = final;
              source = amaneSource;
              useMesaIcds = true;
            };
          })
        ];
      };

      mkDevShell =
        system:
        import ./devshell.nix {
          pkgs = import nixpkgs {
            inherit system;
            config.allowUnfree = true;
          };
        };
    in
    {
      devShells.${linuxSystem} = {
        default = mkDevShell linuxSystem;
        amane = import ./common/amane_dev.nix { pkgs = amadeusPkgs; };
      };
      devShells.${darwinSystem}.default = mkDevShell darwinSystem;

      checks = nixpkgs.lib.genAttrs [ linuxSystem darwinSystem ] (system: {
        browser-tools = nixpkgs.legacyPackages.${system}.callPackage ./browser/build.nix { };
      });

      packages.${linuxSystem} = {
        amane = self.nixosConfigurations.default.pkgs.amane;
        amane_amadeus = amadeusPkgs.amane;
        obs-backgroundremoval = self.nixosConfigurations.default.pkgs.obs-backgroundremoval;

        amadeus = import ./amadeus/default.nix {
          inherit inputs;
          pkgs = amadeusPkgs;
        };

        private-fonts = import ./common/private-fonts.nix { pkgs = amadeusPkgs; };
      };

      nixosConfigurations.default = nixpkgs.lib.nixosSystem {
        system = linuxSystem;
        specialArgs = {
          inherit inputs linuxSystem;
        };
        modules = [
          inputs.disko.nixosModules.disko
          ./common/default.nix
          ./nixos/configuration.nix
          xremap.nixosModules.default
          home-manager.nixosModules.home-manager
          {
            nixpkgs.overlays = [
              packagesOverlayShared
              packagesOverlayNixos
            ];
            home-manager.useGlobalPkgs = true;
            home-manager.useUserPackages = true;
            home-manager.backupFileExtension = "backup";
            home-manager.extraSpecialArgs = {
              inherit inputs;
              isLinux = true;
            };
            home-manager.users.and-rs = {
              imports = [ ./common/home-manager/home.nix ];
            };
          }
        ];
      };

      darwinConfigurations.M1 = nix-darwin.lib.darwinSystem {
        system = darwinSystem;
        specialArgs = { inherit inputs; };
        modules = [
          ./darwin/configuration.nix
          ./common/default.nix
          { nixpkgs.overlays = [ packagesOverlayShared ]; }
          home-manager.darwinModules.home-manager
          {
            home-manager.useGlobalPkgs = true;
            home-manager.useUserPackages = true;
            home-manager.extraSpecialArgs = {
              inherit inputs;
              isLinux = false;
            };
            home-manager.users.and-rs = {
              imports = [ ./common/home-manager/home.nix ];
            };
          }
        ];
      };
    };
}
