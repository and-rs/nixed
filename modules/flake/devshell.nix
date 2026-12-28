{ inputs, ... }:
{
  perSystem =
    { system, ... }:
    let
      pkgs = import inputs.nixpkgs {
        inherit system;
        config.allowUnfree = true;
      };
    in
    {
      devShells.default = pkgs.mkShell {
        packages = with pkgs; [
          ssm-session-manager-plugin
          terraform
          awscli2
          just
          jq
          zip
          shellcheck
          python3
          bun
        ];
      };
    };
}
