#!/usr/bin/env bash
# Run only from a NixOS installer USB. This script ERASES BOTH internal SSDs.
set -euo pipefail
# Disko and nixos-install must create directories readable by system services.
umask 022

script_dir="$(dirname -- "${BASH_SOURCE[0]}")"
cd -- "${script_dir}/.."

if [[ ${EUID} != 0 ]]; then
	echo 'Run from the installer with: sudo bash nixos/install.sh' >&2
	exit 1
fi
if ! findmnt --mountpoint /iso >/dev/null; then
	echo 'Refusing: boot a NixOS installer USB first (/iso must be mounted).' >&2
	exit 1
fi
if [[ ! -d /sys/firmware/efi ]]; then
	echo 'Refusing: boot the installer in UEFI mode.' >&2
	exit 1
fi
for secure_boot in /sys/firmware/efi/efivars/SecureBoot-*; do
	[[ -f "${secure_boot}" ]] || continue
	if secure_boot_value="$(od -An -j4 -N1 -tu1 "${secure_boot}" | tr -d ' ')" &&
		[[ "${secure_boot_value}" == 1 ]]; then
		echo 'Refusing: disable firmware Secure Boot for hibernation first.' >&2
		exit 1
	fi
done
if findmnt --mountpoint /mnt >/dev/null; then
	echo 'Refusing: /mnt is already mounted. Check mounts before retrying.' >&2
	exit 1
fi

# OBS requires its private cache; a base installation needs no AWS credentials.
readonly NIX_FEATURES='nix-command flakes'
readonly NIXOS_CONFIG='.#nixosConfigurations.default.config'
obs_enabled="$(nix --extra-experimental-features "${NIX_FEATURES}" \
	eval --json "${NIXOS_CONFIG}.nixed.features.obs.enable")"
if [[ "${obs_enabled}" == true ]]; then
	# Supply a fresh exported AWS INI credential file from outside this checkout.
	credentials="${1:?OBS enabled: supply /path/to/cache-credentials}"
	[[ -f "${credentials}" && -s "${credentials}" ]] || {
		echo 'Missing/empty AWS credential file' >&2
		exit 1
	}
	credentials="$(realpath "${credentials}")"
	case "${credentials}" in
	"${PWD}"/*)
		echo 'Keep AWS credentials outside the repository.' >&2
		exit 1
		;;
	esac
	install -d -m 0700 /var/lib/nix/nixed-cache
	if [[ "${credentials}" != /var/lib/nix/nixed-cache/credentials ]]; then
		install -m 0600 "${credentials}" /var/lib/nix/nixed-cache/credentials
	fi
	export AWS_SHARED_CREDENTIALS_FILE=/var/lib/nix/nixed-cache/credentials
	export AWS_PROFILE=default
	unset AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN

	cache="$(nix --extra-experimental-features "${NIX_FEATURES}" eval --raw \
		"${NIXOS_CONFIG}.nix.settings.extra-substituters" --apply builtins.head)"
	public_key="$(nix --extra-experimental-features "${NIX_FEATURES}" eval --raw \
		"${NIXOS_CONFIG}.nix.settings.extra-trusted-public-keys" \
		--apply builtins.head)"
	plugin="$(nix --extra-experimental-features "${NIX_FEATURES}" \
		eval --raw .#obs-backgroundremoval.outPath)"

	# Verify cache access and trust before erasing disks.
	nix --extra-experimental-features "${NIX_FEATURES}" store verify \
		--store "${cache}" --recursive --no-contents \
		--extra-trusted-public-keys "${public_key}" "${plugin}"

	# Configure both daemon and root CLI without putting secrets in nix.conf.
	install -d -m 0755 /run/systemd/system/nix-daemon.service.d
	cat >/run/systemd/system/nix-daemon.service.d/nixed-cache.conf <<'EOF'
[Service]
Environment=AWS_SHARED_CREDENTIALS_FILE=/var/lib/nix/nixed-cache/credentials
Environment=AWS_PROFILE=default
EOF
	cat >>/etc/nix/nix.conf <<EOF
extra-substituters = ${cache}
extra-trusted-public-keys = ${public_key}
EOF
	systemctl daemon-reload
	systemctl restart nix-daemon.service
fi

readonly MAIN_DISK=/dev/disk/by-id/nvme-Micron_2450_MTFDKBA1T0TFK_21483340DB72
readonly SLOW_DISK=/dev/disk/by-id/nvme-HFM128GDJTNG-8310A_CD97N614711207N5E
for disk in "${MAIN_DISK}" "${SLOW_DISK}"; do
	[[ -b "${disk}" ]] || {
		echo "Missing disk: ${disk}" >&2
		exit 1
	}
	lsblk -o NAME,SIZE,MODEL,SERIAL,FSTYPE,MOUNTPOINTS "${disk}"
done

echo 'ALL partitions and data on BOTH disks above will be destroyed.'
echo 'Back up elsewhere and disable firmware Secure Boot before continuing.'
read -r -p 'Type ERASE BOTH SSDS to continue: ' confirmation
[[ "${confirmation}" == 'ERASE BOTH SSDS' ]] || exit 1

# Catch configuration/evaluation failures BEFORE touching either disk.
nix --extra-experimental-features "${NIX_FEATURES}" \
	eval --raw "${NIXOS_CONFIG}.system.build.toplevel.drvPath"

# Never write this key into the repository or the Nix store.
if [[ -e /run/nixed-slow.key ]]; then
	echo 'Refusing to overwrite /run/nixed-slow.key; check prior attempt.' >&2
	exit 1
fi
trap 'rm -f /run/nixed-slow.key' EXIT
# Keep key creation private without restricting the rest of the installation.
(
	umask 077
	head -c 64 /dev/urandom >/run/nixed-slow.key
)

# Build/run the Disko version locked by this flake, not an unpinned CLI.
nix --extra-experimental-features "${NIX_FEATURES}" \
	build "${NIXOS_CONFIG}.system.build.destroyFormatMount" \
	--out-link /run/nixed-disko
/run/nixed-disko/bin/disko-destroy-format-mount --yes-wipe-all-disks

install -d -m 0700 /mnt/var/lib/cryptsetup-keys
install -m 0600 /run/nixed-slow.key /mnt/var/lib/cryptsetup-keys/slow.key
cryptsetup open --test-passphrase \
	--key-file /mnt/var/lib/cryptsetup-keys/slow.key \
	/dev/disk/by-partlabel/disk-slow-luks

install -d -m 0755 /mnt/etc/nixos
if [[ "${obs_enabled}" == true ]]; then
	install -d -m 0700 /mnt/var/lib/nix/nixed-cache
	install -m 0600 /var/lib/nix/nixed-cache/credentials \
		/mnt/var/lib/nix/nixed-cache/credentials
fi
# Retain the exact checkout, including local changes and lock file.
cp -a . /mnt/etc/nixos/
nixos-install --flake /mnt/etc/nixos#default --no-root-passwd
nixos-enter --root /mnt -c 'passwd and-rs'

echo 'Installed. Restore SSH/age keys before enabling Hetzner or browser limits.'
echo 'For private fonts: gh auth login (and-rs), then just aws netrc'
echo 'After reboot, rebuild with: just nixos-switch'
