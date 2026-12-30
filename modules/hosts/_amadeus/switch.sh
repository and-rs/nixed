#!/usr/bin/env bash
# Build, compare, and activate Amadeus packages and Hjem dotfiles.
set -euo pipefail

readonly PROFILE=/nix/var/nix/profiles/default
readonly BUNDLE_ATTR=packages.x86_64-linux.amadeus
readonly AMANE_STATE="${HOME}/.local/state/nixed/amane"

# For dotfiles recovery, use Hjem's standalone rollback with this state dir.
readonly STATE_HOME="${XDG_STATE_HOME:-${HOME}/.local/state}"
readonly HJEM_STATE="${STATE_HOME}/nixed/amadeus-dotfiles"
readonly CURRENT_MANIFEST="${HJEM_STATE}/current/manifest.json"

manifest_derivation() {
	local home_arg
	# Pass HOME as data without allowing Nix string interpolation.
	home_arg="$(jq -nr --arg home "${HOME}" \
		'$home | @json | @json | split("${") | join("\\${")')"
	nix eval --raw .#hjemConfigurations.amadeus.manifest \
		--apply "manifest: (manifest (builtins.fromJSON ${home_arg})).drvPath"
}

# Check a candidate manifest ($1) against CURRENT_MANIFEST and existing files.
check_managed_targets() {
	local targets target source
	targets="$(jq -er '.files[].target' "$1")"
	while IFS= read -r target; do
		if [[ ! -e ${target} && ! -L ${target} ]]; then
			continue
		fi
		# Require explicit handover because Hjem can replace unmanaged files.
		if [[ -L "${target}" && -r "${CURRENT_MANIFEST}" ]] &&
			source="$(readlink -- "${target}")" &&
			jq -e --arg target "${target}" --arg source "${source}" \
				'any(.files[]; .target == $target and .source == $source)' \
				"${CURRENT_MANIFEST}" >/dev/null; then
			continue
		fi
		printf 'Move the unmanaged dotfile aside before switching: %s\n' \
			"${target}" >&2
		return 1
	done <<<"${targets}"
}

installed_bundle() {
	nix profile list --profile "${PROFILE}" --json |
		jq -c --arg attr "${BUNDLE_ATTR}" '
        [.elements | to_entries[] | select(.value.attrPath == $attr)]
        | if length > 1 then error("Multiple Amadeus bundles installed")
          else first // empty end
      '
}

# Print the candidate manifest's ($1) changed targets versus CURRENT_MANIFEST.
compare_dotfiles() {
	local manifest=$1 current="${CURRENT_MANIFEST}"
	local target old new change old_mode new_mode
	if [[ ! -e "${current}" && ! -L "${current}" ]]; then
		current=/dev/null
	fi
	# Pipe intentionally: pipefail propagates jq errors to the caller.
	# ast-grep-ignore: no-pipe-while
	jq -jn --slurpfile before "${current}" --slurpfile after "${manifest}" '
    INDEX($before[0].files[]?; .target) as $old
    | INDEX($after[0].files[]; .target) as $new
    | ($old + $new | keys[]) as $target
    | ($old[$target].source // "") as $before
    | ($new[$target].source // "") as $after
    | select($before != $after)
    | $target, "\u0000", $before, "\u0000", $after, "\u0000"
  ' |
		while IFS= read -r -d '' target &&
			IFS= read -r -d '' old &&
			IFS= read -r -d '' new; do
			if [[ -z "${old}" ]]; then
				change=Added
			elif [[ -z "${new}" ]]; then
				change=Removed
			elif [[ -f "${old}" && -f "${new}" ]] && cmp -s -- "${old}" "${new}" &&
				old_mode="$(stat -Lc %a -- "${old}")" &&
				new_mode="$(stat -Lc %a -- "${new}")" &&
				[[ "${old_mode}" == "${new_mode}" ]]; then
				# Checkout paths can change even when a file or directory is identical.
				continue
			elif [[ -d "${old}" && -d "${new}" ]] &&
				diff -qr --no-dereference -- "${old}/" "${new}/" >/dev/null; then
				continue
			else
				change=Changed
			fi
			if [[ "${target}" == "${HOME}/"* ]]; then
				# Show a home-relative label with a literal tilde.
				# shellcheck disable=SC2088
				target="~/${target#"${HOME}/"}"
			fi
			printf '  %s  %s\n' "${change}" "${target}"
		done
}

# Print package and dotfile changes for the installed entry and candidate build.
# Arguments: profile entry JSON, bundle path, manifest path, dix executable.
show_changes() {
	local installed=$1 bundle=$2 manifest=$3 dix=$4
	local previous changes
	printf '\nPackages\n'
	previous="$(jq -r 'select(.value.active) | .value.storePaths[]' \
		<<<"${installed}")"
	if [[ -z "${previous}" ]]; then
		printf '  No active Amadeus bundle to compare.\n'
	elif [[ "${previous}" == "${bundle}" ]]; then
		printf '  No changes.\n'
	else
		"${dix}" diff "${previous}" "${bundle}"
	fi

	printf '\nDotfiles\n'
	changes="$(compare_dotfiles "${manifest}")"
	if [[ -n "${changes}" ]]; then
		printf '%s\n' "${changes}"
	else
		printf '  No changes.\n'
	fi
}

# Install or upgrade the candidate ($2) in PROFILE using the installed entry
# JSON ($1). Refuse to upgrade an inactive entry or one from another checkout.
update_profile() {
	local installed=$1 bundle=$2 action element origin cert_file
	if [[ -z "${installed}" ]]; then
		action=install
		element=.#amadeus
	elif jq -e --arg bundle "${bundle}" \
		'.value.active and (.value.storePaths == [$bundle])' \
		<<<"${installed}" >/dev/null; then
		return
	else
		origin="$(nix flake metadata --json . | jq -er .originalUrl)"
		if ! jq -e --arg origin "${origin}" \
			'.value.active and .value.originalUrl == $origin' \
			<<<"${installed}" >/dev/null; then
			echo 'Amadeus bundle is inactive or from another checkout.' >&2
			return 1
		fi
		action=upgrade
		# Older Nix selects by attribute; newer manifests provide the element name.
		element="$(jq -r --arg attr "${BUNDLE_ATTR}" \
			'.key | if type == "number" then $attr else . end' <<<"${installed}")"
	fi
	cert_file="${NIX_SSL_CERT_FILE:-/etc/ssl/certs/ca-certificates.crt}"
	sudo env NIX_SSL_CERT_FILE="${cert_file}" \
		nix --extra-experimental-features 'nix-command flakes' profile "${action}" \
		--profile "${PROFILE}" "${element}"
}

# Activate the candidate manifest ($1) under HJEM_STATE and refresh Amane.
activate_home() {
	local manifest=$1 amane_service="${HOME}/.config/systemd/user/amane.service"
	local previous next cleared_local_amane=0
	previous="$(readlink -f "${amane_service}" 2>/dev/null || true)"
	nix run .#hjem -- standalone switch \
		--state-dir "${HJEM_STATE}" --manifest "${manifest}"
	if [[ -L "${AMANE_STATE}/release" ]]; then
		unlink "${AMANE_STATE}/release"
		cleared_local_amane=1
	fi
	next="$(readlink -f "${amane_service}" 2>/dev/null || true)"
	if ((cleared_local_amane)) || [[ "${previous}" != "${next}" ]]; then
		systemctl --user daemon-reload
		systemctl --user try-restart amane.service
	fi
	"${PROFILE}/bin/amadeus-sync-fonts"
	"${PROFILE}/bin/amadeus-chrome-extensions"
}

# Lock deployment, build and report changes, then activate packages and home.
main() {
	local script_dir kernel
	local nix_features='extra-experimental-features = nix-command flakes'
	if (($# != 0)); then
		echo 'Usage: switch.sh' >&2
		return 2
	fi
	if ((EUID == 0)) || ! kernel="$(uname -s)" ||
		[[ "${kernel}" != Linux || -e /etc/NIXOS ]]; then
		echo 'Run this as the desktop user on Amadeus.' >&2
		return 1
	fi
	script_dir="$(dirname -- "${BASH_SOURCE[0]}")"
	cd -- "${script_dir}/../../.."
	export NIX_CONFIG="${NIX_CONFIG:+${NIX_CONFIG}$'\n'}${nix_features}"
	if [[ -e /etc/nix/nixed-netrc ]]; then
		export NIX_CONFIG="${NIX_CONFIG}"$'\n'"netrc-file = /etc/nix/nixed-netrc"
	fi
	mkdir -p "${AMANE_STATE}"
	exec 9>"${AMANE_STATE}/deploy.lock"
	if ! flock -n 9; then
		echo 'Stop amane-watch or wait for the other switch to finish.' >&2
		return 1
	fi
	systemctl --user show-environment >/dev/null

	local tools manifest_drv manifest bundle installed
	BUILD_LINKS="$(mktemp -d)"
	readonly BUILD_LINKS
	trap 'rm -f -- "${BUILD_LINKS}/tools" "${BUILD_LINKS}/manifest" "${BUILD_LINKS}/bundle"
        rmdir -- "${BUILD_LINKS}"' EXIT
	nix build --out-link "${BUILD_LINKS}/tools" .#amadeus-switch-tools
	tools="${BUILD_LINKS}/tools/bin"
	printf '\nBuilding dotfiles\n'
	manifest_drv="$(manifest_derivation)"
	"${tools}/rom" build "${manifest_drv}^out" -- \
		--out-link "${BUILD_LINKS}/manifest"
	manifest="$(readlink -f "${BUILD_LINKS}/manifest")"
	check_managed_targets "${manifest}"
	nix run .#hjem -- standalone build \
		--state-dir "${HJEM_STATE}" --manifest "${manifest}"
	printf '\nBuilding packages\n'
	"${tools}/rom" build .#amadeus -- --out-link "${BUILD_LINKS}/bundle"
	bundle="$(readlink -f "${BUILD_LINKS}/bundle")"
	installed="$(installed_bundle)"
	show_changes "${installed}" "${bundle}" "${manifest}" "${tools}/dix"

	printf '\nActivating Amadeus\n'
	update_profile "${installed}" "${bundle}"
	local service=share/systemd/user/amane.service
	if ! [[ "${PROFILE}/${service}" -ef "${bundle}/${service}" ]]; then
		echo 'Amadeus profile did not expose the expected user service.' >&2
		return 1
	fi
	activate_home "${manifest}"
}

main "$@"
