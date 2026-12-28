{ inputs, ... }:
{
  perSystem =
    { system, ... }:
    {
      checks.browser-tools =
        inputs.nixpkgs.legacyPackages.${system}.callPackage ../apps/browser/build.nix
          { };
    };
}
