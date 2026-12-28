{ ... }:
{
  flake.modules.home.git =
    {
      pkgs,
      lib,
      palette,
      paletteScript,
      ...
    }:
    let
      deltaConfig =
        pkgs.runCommand "gitconfig_delta"
          {
            nativeBuildInputs = [
              pkgs.nushell
              pkgs.jq
            ];
          }
          ''
            set -o pipefail
            diffs="$(nu --no-config-file ${paletteScript} diff-backgrounds \
              ${lib.escapeShellArg palette.bg} \
              ${lib.escapeShellArg palette.red} \
              ${lib.escapeShellArg palette.green})"
            red_bg="$(jq -er '.diff_red_bg' <<< "$diffs")"
            green_bg="$(jq -er '.diff_green_bg' <<< "$diffs")"

            cat > "$out" <<EOF
            [delta "general"]
                minus-style                   = red strike "$red_bg"
                minus-non-emph-style          = red strike "$red_bg"
                minus-empty-line-marker-style = red strike "$red_bg"
                minus-emph-style              = red bold reverse "$red_bg"

                plus-style                    = green "$green_bg"
                plus-non-emph-style           = green "$green_bg"
                plus-empty-line-marker-style  = green "$green_bg"
                plus-emph-style               = green bold reverse "$green_bg"

                line-numbers-minus-style      = red bold
                line-numbers-plus-style       = green bold

                whitespace-error-style        = reverse
                hunk-header-decoration-style  = blue box
                hunk-header-style             = line-number white
                line-numbers-zero-style       = white
                zero-style                    = white
            EOF
          '';

      gitConfig = pkgs.writeText "gitconfig" ''
        [init]
        	defaultBranch = "main"

        [core]
          pager = delta

        [interactive]
          diffFilter = delta --color-only

        [include]
            path = ~/.gitconfig_delta

        [delta]
          features = general
          pager = less -R -S
          wrap-max-lines = 0
          max-line-length = 0
          diff-so-fancy = true
          line-numbers = true
          navigate = true

        [user]
          name = "and-rs"
          email = "deserd@protonmail.com"

        [credential "https://github.com"]
        	useHttpPath = true
        	helper = !/usr/bin/env gh auth git-credential

        [credential "https://gist.github.com"]
        	helper = !/usr/bin/env gh auth git-credential

        [credential "https://gitlab.com"]
        	helper = !/usr/bin/env glab auth git-credential

        [includeIf "gitdir:~/Work/"]
            path = ~/.gitconfig_work
      '';
      gitIgnore = pkgs.writeText "git_ignore" ''
        .env
        local_scripts/
      '';
    in
    {
      homeFiles = {
        ".gitconfig" = gitConfig;
        ".gitconfig_delta" = deltaConfig;
      };
      xdgConfig."git/ignore" = gitIgnore;
    };

  flake.modules.home.gitWork =
    { pkgs, ... }:
    let
      account = "pjbauti2_amadeus";
      email = "juanandres.bautista+amadeus@amadeus.com";
    in
    {
      homeFiles.".gitconfig_work" = pkgs.writeText "gitconfig_work" ''
        [user]
          name = "${account}"
          email = "${email}"

        [credential "https://github.com"]
          username = "${account}"
          helper =
          helper = "!f() { \
            test \"$1\" = get || return 0; \
            token=$(gh auth token --hostname github.com --user ${account}) || { printf 'quit=1\\n'; return 1; }; \
            printf 'username=${account}\\npassword=%s\\n' \"$token\"; \
          }; f"

        [core]
         sshCommand = "ssh -i ~/.ssh/id_rsa -o IdentitiesOnly=yes"

        [url "git@ssh.dev.azure.com:v3/"]
         insteadOf = ssh://git@ssh.dev.azure.com/v3/
      '';
    };
}
