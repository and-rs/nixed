#!/usr/bin/env bash
set -euo pipefail

if ((EUID == 0)) || [[ $(uname -s) != Linux || -e /etc/NIXOS ]]; then
	echo 'Run this as the desktop user on Amadeus.' >&2
	exit 1
fi

cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../../.."
export NIX_CONFIG="${NIX_CONFIG:+$NIX_CONFIG$'\n'}extra-experimental-features = nix-command flakes"
if [[ -e /etc/nix/nixed-netrc ]]; then
	export NIX_CONFIG="${NIX_CONFIG}"$'\n'"netrc-file = /etc/nix/nixed-netrc"
fi
amane_state="$HOME/.local/state/nixed/amane"
# For dotfiles recovery, use Hjem's standalone rollback with this state dir.
hjem_state="${XDG_STATE_HOME:-$HOME/.local/state}/nixed/amadeus-dotfiles"
profile=/nix/var/nix/profiles/default
bundle_attr=packages.x86_64-linux.amadeus

mkdir -p "$amane_state"
exec 9>"$amane_state/deploy.lock"
if ! flock -n 9; then
	echo 'Stop amane-watch or wait for the other switch to finish.' >&2
	exit 1
fi
systemctl --user show-environment >/dev/null

# Pass HOME as data without allowing Nix string interpolation.
home_arg=$(jq -nr --arg home "$HOME" '$home | @json | @json | split("${") | join("\\${")')
manifest_drv=$(nix eval --raw .#hjemConfigurations.amadeus.manifest \
	--apply "manifest: (manifest (builtins.fromJSON $home_arg)).drvPath")
manifest=$(nix build --no-link --print-out-paths "$manifest_drv^out")
hjem_args=(--manifest "$manifest")
targets=$(jq -er '.files[].target' "$manifest")
current="$hjem_state/current/manifest.json"
while IFS= read -r target; do
	if [[ ! -e $target && ! -L $target ]]; then
		continue
	fi
	# Hjem can back up and replace unmanaged files. Require an explicit handover.
	if [[ -L $target && -r $current ]] && jq -e \
		--arg target "$target" --arg source "$(readlink -- "$target")" \
		'any(.files[]; .target == $target and .source == $source)' "$current" >/dev/null; then
		continue
	fi
	printf 'Move the unmanaged dotfile aside before switching: %s\n' "$target" >&2
	exit 1
done <<<"$targets"

nix run .#hjem -- standalone build --state-dir "$hjem_state" "${hjem_args[@]}"
bundle=$(nix build --no-link --print-out-paths .#amadeus)

installed=$(nix profile list --profile "$profile" --json | jq -c --arg attr "$bundle_attr" \
	'[.elements | to_entries[] | select(.value.attrPath == $attr)] | if length > 1 then error("Multiple Amadeus bundles installed") else first // empty end')
action=
if [[ -z $installed ]]; then
	action=install
	element=.#amadeus
elif ! jq -e --arg bundle "$bundle" '.value.active and (.value.storePaths == [$bundle])' <<<"$installed" >/dev/null; then
	origin=$(nix flake metadata --json . | jq -er .originalUrl)
	if ! jq -e --arg origin "$origin" '.value.active and .value.originalUrl == $origin' <<<"$installed" >/dev/null; then
		echo 'The installed Amadeus bundle is inactive or is from another checkout.' >&2
		exit 1
	fi
	action=upgrade
	# Older Nix selects by attribute; newer manifests provide the element name.
	element=$(jq -r --arg attr "$bundle_attr" '.key | if type == "number" then $attr else . end' <<<"$installed")
fi
if [[ -n $action ]]; then
	sudo env NIX_SSL_CERT_FILE="${NIX_SSL_CERT_FILE:-/etc/ssl/certs/ca-certificates.crt}" \
		nix --extra-experimental-features 'nix-command flakes' profile "$action" \
		--profile "$profile" "$element"
fi
if ! [[ "$profile/share/systemd/user/amane.service" -ef "$bundle/share/systemd/user/amane.service" ]]; then
	echo 'The Amadeus profile did not expose the expected packaged user service.' >&2
	exit 1
fi

amane_service_link="$HOME/.config/systemd/user/amane.service"
prev_amane_service=$(readlink -f "$amane_service_link" 2>/dev/null || true)
nix run .#hjem -- standalone switch --state-dir "$hjem_state" "${hjem_args[@]}"
cleared_local_amane=0
if [[ -L $amane_state/release ]]; then
	unlink "$amane_state/release"
	cleared_local_amane=1
fi
next_amane_service=$(readlink -f "$amane_service_link" 2>/dev/null || true)
if [[ $cleared_local_amane -eq 1 || $prev_amane_service != "$next_amane_service" ]]; then
	systemctl --user daemon-reload
	systemctl --user try-restart amane.service
fi
"$profile/bin/amadeus-sync-fonts"
"$profile/bin/amadeus-chrome-extensions"
