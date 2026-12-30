{
  inputs,
  self,
  ...
}:
{
  flake.modules.home.amane =
    {
      pkgs,
      palette,
      fonts,
      radii,
      ...
    }:
    {
      xdgConfig."amane/theme.json" = pkgs.writeText "amane-theme.json" (
        builtins.toJSON {
          inherit (palette)
            bg
            fg
            surface1
            surface2
            surface3
            surface4
            ;
          accent = palette.blue;
          success = palette.green;
          destructive = palette.red;
          font = fonts.ui;
          mono_font = fonts.mono;
          # grain, soft_value, underwater
          transition_effect = "soft_value";
          transition_duration_ms = 150;
          transition_opacity = 0.2;
          radius = {
            inherit (radii) small normal large;
          };
        }
      );
    };

  flake.nixosModules.amane =
    { pkgs, ... }:
    {
      nixpkgs.overlays = [
        (final: _prev: {
          amane = self.packages.${final.stdenv.hostPlatform.system}.amane;
        })
      ];
      systemd.packages = [ pkgs.amane ];
      systemd.user.services.amane = {
        overrideStrategy = "asDropin";
        wantedBy = [ "graphical-session.target" ];
      };
    };

  perSystem =
    {
      lib,
      pkgs,
      system,
      ...
    }:
    lib.mkIf (system == "x86_64-linux") (
      let
        amane = import ./_amane/package.nix {
          inherit pkgs;
          source = ../apps/amane;
          inherit (inputs) crane;
        };
      in
      {
        packages = {
          inherit (pkgs) watchexec;
          amane = amane.wrap false;
          amane_amadeus = amane.wrap true;
        };
        devShells.amane = amane.devShell;
      }
    );
}
