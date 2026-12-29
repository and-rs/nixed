#!/usr/bin/env bash
set -euo pipefail

profile=/nix/var/nix/profiles/default
bundle_attr=packages.x86_64-linux.amadeus
amane_state="$HOME/.local/state/nixed/amane"

# For dotfiles recovery, use Hjem's standalone rollback with this state dir.
hjem_state="${XDG_STATE_HOME:-$HOME/.local/state}/nixed/amadeus-dotfiles"
current_manifest="$hjem_state/current/manifest.json"

manifest_derivation() {
	local home_arg
	# Pass HOME as data without allowing Nix string interpolation.
	home_arg=$(jq -nr --arg home "$HOME" '$home | @json | @json | split("${") | join("\\${")')
	nix eval --raw .#hjemConfigurations.amadeus.manifest \
		--apply "manifest: (manifest (builtins.fromJSON $home_arg)).drvPath"
}

check_managed_targets() {
	local targets target
	targets=$(jq -er '.files[].target' "$1")
	while IFS= read -r target; do
		if [[ ! -e $target && ! -L $target ]]; then
			continue
		fi
		# Hjem can back up and replace unmanaged files. Require an explicit handover.
		if [[ -L $target && -r $current_manifest ]] && jq -e \
			--arg target "$target" --arg source "$(readlink -- "$target")" \
			'any(.files[]; .target == $target and .source == $source)' "$current_manifest" >/dev/null; then
			continue
		fi
		printf 'Move the unmanaged dotfile aside before switching: %s\n' "$target" >&2
		return 1
	done <<<"$targets"
}

installed_bundle() {
	nix profile list --profile "$profile" --json | jq -c --arg attr "$bundle_attr" '
		[.elements | to_entries[] | select(.value.attrPath == $attr)]
		| if length > 1 then error("Multiple Amadeus bundles installed") else first // empty end
	'
}

compare_dotfiles() {
	local manifest=$1 current=$current_manifest
	local target old new change
	if [[ ! -e $current && ! -L $current ]]; then
		current=/dev/null
	fi
	jq -jn --slurpfile before "$current" --slurpfile after "$manifest" '
		INDEX($before[0].files[]?; .target) as $old
		| INDEX($after[0].files[]; .target) as $new
		| ($old + $new | keys[]) as $target
		| ($old[$target].source // "") as $before | ($new[$target].source // "") as $after
		| select($before != $after) | $target, "\u0000", $before, "\u0000", $after, "\u0000"
	' |
		while IFS= read -r -d '' target && IFS= read -r -d '' old && IFS= read -r -d '' new; do
			if [[ -z $old ]]; then
				change=Added
			elif [[ -z $new ]]; then
				change=Removed
			# Checkout paths can change even when a file or directory is identical.
			elif [[ -f $old && -f $new ]] && cmp -s -- "$old" "$new" &&
				[[ $(stat -Lc %a -- "$old") == "$(stat -Lc %a -- "$new")" ]]; then
				continue
			elif [[ -d $old && -d $new ]] && diff -qr --no-dereference -- "$old/" "$new/" >/dev/null; then
				continue
			else
				change=Changed
			fi
			if [[ $target == "$HOME/"* ]]; then
				target="~/${target#"$HOME/"}"
			fi
			printf '  %s  %s\n' "$change" "$target"
		done
}

show_changes() {
	local installed=$1 bundle=$2 manifest=$3 dix=$4
	local previous changes
	printf '\nPackages\n'
	previous=$(jq -r 'select(.value.active) | .value.storePaths[]' <<<"$installed")
	if [[ -z $previous ]]; then
		printf '  No active Amadeus bundle to compare.\n'
	elif [[ $previous == "$bundle" ]]; then
		printf '  No changes.\n'
	else
		"$dix" diff "$previous" "$bundle"
	fi

	printf '\nDotfiles\n'
	changes=$(compare_dotfiles "$manifest")
	if [[ -n $changes ]]; then
		printf '%s\n' "$changes"
	else
		printf '  No changes.\n'
	fi
}

update_profile() {
	local installed=$1 bundle=$2 action element origin
	if [[ -z $installed ]]; then
		action=install
		element=.#amadeus
	elif jq -e --arg bundle "$bundle" '.value.active and (.value.storePaths == [$bundle])' <<<"$installed" >/dev/null; then
		return
	else
		origin=$(nix flake metadata --json . | jq -er .originalUrl)
		if ! jq -e --arg origin "$origin" '.value.active and .value.originalUrl == $origin' <<<"$installed" >/dev/null; then
			echo 'The installed Amadeus bundle is inactive or is from another checkout.' >&2
			return 1
		fi
		action=upgrade
		# Older Nix selects by attribute; newer manifests provide the element name.
		element=$(jq -r --arg attr "$bundle_attr" '.key | if type == "number" then $attr else . end' <<<"$installed")
	fi
	sudo env NIX_SSL_CERT_FILE="${NIX_SSL_CERT_FILE:-/etc/ssl/certs/ca-certificates.crt}" \
		nix --extra-experimental-features 'nix-command flakes' profile "$action" \
		--profile "$profile" "$element"
}

activate_home() {
	local manifest=$1 amane_service="$HOME/.config/systemd/user/amane.service"
	local previous next cleared_local_amane=0
	previous=$(readlink -f "$amane_service" 2>/dev/null || true)
	nix run .#hjem -- standalone switch --state-dir "$hjem_state" --manifest "$manifest"
	if [[ -L $amane_state/release ]]; then
		unlink "$amane_state/release"
		cleared_local_amane=1
	fi
	next=$(readlink -f "$amane_service" 2>/dev/null || true)
	if [[ $cleared_local_amane -eq 1 || $previous != "$next" ]]; then
		systemctl --user daemon-reload
		systemctl --user try-restart amane.service
	fi
	"$profile/bin/amadeus-sync-fonts"
	"$profile/bin/amadeus-chrome-extensions"
}

main() {
	if (($# != 0)); then
		echo 'Usage: switch.sh' >&2
		return 2
	fi
	if ((EUID == 0)) || [[ $(uname -s) != Linux || -e /etc/NIXOS ]]; then
		echo 'Run this as the desktop user on Amadeus.' >&2
		return 1
	fi
	cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../../.."
	export NIX_CONFIG="${NIX_CONFIG:+$NIX_CONFIG$'\n'}extra-experimental-features = nix-command flakes"
	if [[ -e /etc/nix/nixed-netrc ]]; then
		export NIX_CONFIG="${NIX_CONFIG}"$'\n'"netrc-file = /etc/nix/nixed-netrc"
	fi
	mkdir -p "$amane_state"
	exec 9>"$amane_state/deploy.lock"
	if ! flock -n 9; then
		echo 'Stop amane-watch or wait for the other switch to finish.' >&2
		return 1
	fi
	systemctl --user show-environment >/dev/null

	local tools manifest_drv manifest bundle installed
	build_links=$(mktemp -d)
	trap 'rm -f -- "$build_links/tools" "$build_links/manifest" "$build_links/bundle"; rmdir -- "$build_links"' EXIT
	nix build --out-link "$build_links/tools" .#amadeus-switch-tools
	tools="$build_links/tools/bin"
	printf '\nBuilding dotfiles\n'
	manifest_drv=$(manifest_derivation)
	"$tools/rom" build "$manifest_drv^out" -- --out-link "$build_links/manifest"
	manifest=$(readlink -f "$build_links/manifest")
	check_managed_targets "$manifest"
	nix run .#hjem -- standalone build --state-dir "$hjem_state" --manifest "$manifest"
	printf '\nBuilding packages\n'
	"$tools/rom" build .#amadeus -- --out-link "$build_links/bundle"
	bundle=$(readlink -f "$build_links/bundle")
	installed=$(installed_bundle)
	show_changes "$installed" "$bundle" "$manifest" "$tools/dix"

	printf '\nActivating Amadeus\n'
	update_profile "$installed" "$bundle"
	if ! [[ "$profile/share/systemd/user/amane.service" -ef "$bundle/share/systemd/user/amane.service" ]]; then
		echo 'The Amadeus profile did not expose the expected packaged user service.' >&2
		return 1
	fi
	activate_home "$manifest"
}

main "$@"
