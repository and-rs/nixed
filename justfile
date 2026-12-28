# --- System Management ---

fmt:
  nix --extra-experimental-features 'nix-command flakes' fmt

check-auth:
  aws sts get-caller-identity

gc:
  sudo nix-collect-garbage --delete-old
  sudo nix-store --gc

# --- nixos ---

nixos-switch:
  sudo nixos-rebuild switch --flake .#default

nixos-boot:
  sudo nixos-rebuild boot --flake .#default

# --- darwin ---

darwin-switch:
  sudo darwin-rebuild switch --flake .#M1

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
    --watch apps/amane --watch modules/amane.nix --watch modules/_amane --watch modules/theme --watch flake.lock \
    -- just _amane-switch

# --- font ---

font-encrypt src name:
  #!/usr/bin/env bash
  set -euo pipefail
  mkdir -p secrets/fonts
  archive="{{name}}.tar.gz.age"
  archive_json="$(nix eval --impure --raw --expr "builtins.toJSON \"$archive\"")"
  nix eval --impure --raw --expr "let manifest = import ./modules/packages/_private-fonts-manifest.nix; in if builtins.any (font: font.archive == $archive_json) manifest then \"ok\" else builtins.throw \"unknown private font archive: $archive\"" >/dev/null
  tmp="$(mktemp --suffix=.tar.gz)"
  trap 'rm -f "$tmp"' EXIT
  tar -C "$(dirname "{{src}}")" -czf "$tmp" "$(basename "{{src}}")"
  keys_expr="builtins.concatStringsSep \"\\n\" ((import ./secrets/secrets.nix).\"fonts/$archive\".publicKeys)"
  keys="$(nix eval --impure --raw --expr "$keys_expr")"
  recipients=()
  while IFS= read -r k; do
    [ -n "$k" ] && recipients+=("-r" "$k")
  done <<< "$keys"
  age "${recipients[@]}" -o "secrets/fonts/{{name}}.tar.gz.age" "$tmp"

font-rekey:
  #!/usr/bin/env bash
  set -euo pipefail
  identity="${AGENIX_IDENTITY:-$HOME/.ssh/agenix}"
  shopt -s nullglob
  files=(secrets/fonts/*.age)
  if ((${#files[@]} == 0)); then
    echo "no private font archives found" >&2
    exit 1
  fi

  stage="$(mktemp -d secrets/fonts/.font-rekey.XXXXXX)"
  trap 'rm -rf "$stage"' EXIT

  for file in "${files[@]}"; do
    rule="${file#secrets/}"
    keys_expr="builtins.concatStringsSep \"\\n\" ((import ./secrets/secrets.nix).\"$rule\".publicKeys)"
    keys="$(nix eval --impure --raw --expr "$keys_expr")"
    recipients=()
    while IFS= read -r key; do
      [ -n "$key" ] && recipients+=("-r" "$key")
    done <<< "$keys"
    if ((${#recipients[@]} == 0)); then
      echo "no recipients configured for $rule" >&2
      exit 1
    fi

    staged="$stage/$(basename "$file")"
    age --decrypt --identity "$identity" -- "$file" \
      | age "${recipients[@]}" --output "$staged"
    age --decrypt --identity "$identity" -- "$staged" \
      | tar --list --gzip >/dev/null
  done

  for file in "${files[@]}"; do
    mv -- "$stage/$(basename "$file")" "$file"
  done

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
  bun install --cwd "$HOME/.config/opencode" --frozen-lockfile

# --- Infrastructure ---

plan:
  terraform -chdir=infra/aws/infra plan

clean:
  terraform -chdir=infra/aws/infra destroy
