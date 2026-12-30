# --- System Management ---

fmt:
  nix --extra-experimental-features 'nix-command flakes' fmt

# Check formatting, ShellCheck diagnostics, and Bash syntax conventions.
shell-check:
  #!/usr/bin/env bash
  set -euo pipefail
  git ls-files -z --cached --others --exclude-standard -- '*.sh' '*.bash' | {
    files=()
    while IFS= read -r -d '' script; do
      if [[ -f "${script}" && ! -L "${script}" ]]; then
        files+=("./${script}")
      fi
    done
    if [[ -z ${files[0]:-} ]]; then
      exit 0
    fi
    status=0
    shfmt -i 0 -d "${files[@]}" || status=1
    shellcheck --norc \
      --enable=avoid-nullary-conditions,check-extra-masked-returns,check-set-e-suppressed,deprecate-which \
      --enable=quote-safe-variables,require-double-brackets,require-variable-braces \
      -- "${files[@]}" || status=1
    ast-grep scan --rule tools/shell_style/rules.yml -- "${files[@]}" || status=1
    exit "${status}"
  }

check-auth:
  AWS_REGION="${AWS_REGION:-us-west-2}" aws sts get-caller-identity

gc:
  sudo nix-collect-garbage --delete-old
  sudo nix-store --gc

# --- nixos ---

nixos-switch:
  #!/usr/bin/env bash
  set -euo pipefail
  args=()
  if [[ -e /etc/nix/nixed-netrc ]]; then
    args+=(--option netrc-file /etc/nix/nixed-netrc)
  fi
  sudo nixos-rebuild switch --flake .#default "${args[@]}"

nixos-boot:
  #!/usr/bin/env bash
  set -euo pipefail
  args=()
  if [[ -e /etc/nix/nixed-netrc ]]; then
    args+=(--option netrc-file /etc/nix/nixed-netrc)
  fi
  sudo nixos-rebuild boot --flake .#default "${args[@]}"

# --- darwin ---

darwin-switch:
  #!/usr/bin/env bash
  set -euo pipefail
  args=()
  if [[ -e /etc/nix/nixed-netrc ]]; then
    args+=(--option netrc-file /etc/nix/nixed-netrc)
  fi
  sudo darwin-rebuild switch --flake .#M1 "${args[@]}"

# --- amadeus ---

# Update the Amadeus desktop from this checkout.
amadeus-switch:
  bash modules/hosts/_amadeus/switch.sh

# Install/update the Ubuntu Wayland session launcher for Niri.
amadeus-install-session:
  /nix/var/nix/profiles/default/bin/amadeus-install-session

# --- Amane (with the packaged user service installed) ---

_amane-switch:
  #!/usr/bin/env bash
  set -euo pipefail
  state="$HOME/.local/state/nixed/amane"
  mkdir -p "$state"
  package=amane_amadeus
  if [[ -e /etc/NIXOS ]]; then package=amane; fi
  nix --extra-experimental-features 'nix-command flakes' build --out-link "$state/release" ".#$package"
  systemctl --user restart amane.service

amane-watch:
  #!/usr/bin/env bash
  set -euo pipefail
  state="$HOME/.local/state/nixed/amane"
  mkdir -p "$state"
  exec flock -n "$state/deploy.lock" \
    nix --extra-experimental-features 'nix-command flakes' run .#watchexec -- \
    --on-busy-update queue --shell=none \
    --watch apps/amane --watch modules/amane.nix --watch modules/_amane/package.nix --watch flake.lock \
    -- just _amane-switch

# --- Browser Limits ---

browser-check:
  NIX_CONFIG='experimental-features = nix-command flakes' nix build --no-link 'path:.#checks.'$(NIX_CONFIG='experimental-features = nix-command flakes' nix eval --impure --raw --expr builtins.currentSystem)'.browser-tools'

browser-limits-edit:
  #!/usr/bin/env bash
  set -euo pipefail
  identity="${AGENIX_IDENTITY:-$HOME/.ssh/agenix}"
  if [[ "$(uname -s)" == Darwin ]]; then
    identity="${AGENIX_IDENTITY:-$HOME/.ssh/agenix-darwin}"
  fi
  cd secrets
  agenix -i "$identity" -e browser-limits.age

browser-limits-refresh:
  #!/usr/bin/env bash
  set -euo pipefail
  identity="${AGENIX_IDENTITY:-$HOME/.ssh/agenix}"
  if [[ "$(uname -s)" == Darwin ]]; then
    identity="${AGENIX_IDENTITY:-$HOME/.ssh/agenix-darwin}"
  fi
  keys="$(nix eval --impure --raw --expr 'builtins.concatStringsSep "\n" (import ./secrets/secrets.nix)."browser-limits.age".publicKeys')"
  recipients=()
  while IFS= read -r key; do
    [[ -z "$key" ]] || recipients+=(--recipient "$key")
  done <<< "$keys"
  bun apps/browser/browser-limits/rules.ts --encrypted secrets/browser-limits.age \
    refresh --identity "$identity" "${recipients[@]}"

# --- OpenCode ---

opencode-check:
  bun run --cwd apps/opencode check

opencode-setup:
  bun install --cwd apps/opencode --frozen-lockfile

# --- Infrastructure ---

mod aws 'infra/aws/justfile'

# Enter the Nix devShell with awscli, terraform, and repo tooling.
shell:
  nix --extra-experimental-features 'nix-command flakes' develop
