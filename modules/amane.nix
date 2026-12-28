{
  config,
  inputs,
  self,
  ...
}:
let
  inherit (config.nixed) palette paletteScript;
in
{
  flake.nixosModules.amane =
    { pkgs, ... }:
    {
      nixpkgs.overlays = [
        (final: _prev: {
          amane = self.packages.${final.stdenv.hostPlatform.system}.amane;
        })
      ];
      systemd.packages = [ pkgs.amane ];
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
          inherit pkgs palette paletteScript;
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
