{
  callPackage,
  coreutils,
  google-chrome,
  jq,
  openssl,
  util-linux,
  writeShellApplication,
}:
let
  pageNavigation = callPackage ../browser/page-navigation { };
  tabSearch = callPackage ../browser/tab-search { };
in
writeShellApplication {
  name = "amadeus-chrome-extensions";
  runtimeInputs = [
    coreutils
    jq
    openssl
    util-linux
  ];
  text = ''
    if (( EUID == 0 )); then
      echo 'Run amadeus-chrome-extensions as your regular user.' >&2
      exit 1
    fi

    umask 077
    keys="''${XDG_DATA_HOME:-$HOME/.local/share}/nixed/chrome-extension-keys"
    mkdir -p -- "$keys"
    exec 9>"$keys/.lock"
    flock 9
    work=$(mktemp -d -- "$keys/.pack.XXXXXXXX")
    cleanup() {
      local status=$?
      if (( status != 0 )); then
        printf 'Chrome extension setup failed. To retry: %q\n' "$0" >&2
      fi
      rm -rf -- "$work"
    }
    trap cleanup EXIT

    registry=/usr/share/google-chrome/extensions
    payloads="$registry/nixed"

    pack() {
      local name=$1 source=$2 key="$keys/$1.pem"
      local extension="$work/$name"
      local -a key_flag=()

      cp -R -- "$source" "$extension"
      chmod -R u+w "$extension"
      # Chrome's signed copy uses the signing key's ID. Keep Helium's unpacked ID intact.
      jq 'del(.key)' "$source/manifest.json" > "$work/manifest.json"
      mv -- "$work/manifest.json" "$extension/manifest.json"
      if [[ -f "$key" ]]; then
        key_flag=("--pack-extension-key=$key")
      fi
      if ! XDG_DATA_HOME="$work" ${google-chrome}/bin/google-chrome-stable \
        --user-data-dir="$work/profile" --pack-extension="$extension" "''${key_flag[@]}" \
        || [[ ! -s "$extension.crx" ]]; then
        printf 'Chrome failed to package %s.\n' "$name" >&2
        return 1
      fi
      if [[ ! -f "$key" ]]; then
        chmod 0600 "$extension.pem"
        mv -- "$extension.pem" "$key"
      fi
    }

    publish() {
      local source=$1 destination=$2 temporary="$2.''${work##*/}.tmp"
      sudo install -D -m 0644 -- "$source" "$temporary"
      sudo mv -fT -- "$temporary" "$destination"
    }

    deploy() {
      local name=$1 extension="$work/$1" id version crx previous=""
      id=$(openssl pkey -in "$keys/$name.pem" -pubout -outform DER \
        | openssl dgst -sha256 -r | cut -c 1-32 | tr '0-9a-f' 'a-p')
      version=$(jq -er '.version' "$extension/manifest.json")
      crx="$payloads/$name-$id-$version.crx"
      jq -n --arg path "$crx" --arg version "$version" \
        '{external_crx: $path, external_version: $version}' > "$extension.json"
      printf '%s\n' "$id" > "$extension.id"

      if [[ -f "$payloads/$name.id" ]]; then
        read -r previous < "$payloads/$name.id"
      fi

      publish "$extension.crx" "$crx"
      publish "$extension.json" "$registry/$id.json"
      if [[ "$previous" =~ ^[a-p]{32}$ && "$previous" != "$id" ]]; then
        sudo rm -f -- "$registry/$previous.json"
      fi
      publish "$extension.id" "$payloads/$name.id"
    }

    pack page-navigation ${pageNavigation}/share/page-navigation
    pack tab-search ${tabSearch}/share/tab-search
    deploy page-navigation
    deploy tab-search
    echo 'Chrome extensions installed. Restart Chrome to pick them up.'
  '';
}
