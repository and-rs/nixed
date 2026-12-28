{
  callPackage,
  coreutils,
  jq,
  nix,
  openssl,
  util-linux,
  writeShellApplication,
  name,
  browser,
  systemRegistry ? null,
  browserLimits ? null,
}:
let
  pageNavigation = callPackage ./page-navigation { };
  tabSearch = callPackage ./tab-search { };
in
writeShellApplication {
  inherit name;
  runtimeInputs = [
    coreutils
    jq
    nix
    openssl
    util-linux
  ];
  text = ''
    if (( EUID == 0 )); then
      printf 'Run %s as your regular user.\n' "$0" >&2
      exit 1
    fi

    ${
      if systemRegistry != null then
        "registry=${systemRegistry}"
      else
        ''registry="''${1:?Expected an external extensions directory}"''
    }
    payloads="$registry/nixed"
    privileged=(${if systemRegistry != null then "sudo" else ""})

    umask 077
    keys="''${XDG_DATA_HOME:-$HOME/.local/share}/nixed/chrome-extension-keys"
    mkdir -p -- "$keys"
    exec 9>"$keys/.lock"
    flock 9
    work=$(mktemp -d -- "$keys/.pack.XXXXXXXX")
    cleanup() {
      local status=$?
      if (( status != 0 )); then
        printf 'Extension setup failed for %s.\n' "$registry" >&2
      fi
      rm -rf -- "$work"
    }
    trap cleanup EXIT

    extension_id() {
      openssl pkey -in "$1" -pubout -outform DER \
        | openssl dgst -sha256 -r | cut -c 1-32 | tr '0-9a-f' 'a-p'
    }

    next_version() {
      jq -ner --arg source "$1" --arg installed "$2" '
        def parts: (split(".") | map(tonumber) + [0, 0, 0, 0])[:4];
        def bump:
          if length == 0 then error("Chrome extension version exhausted")
          elif .[-1] < 65535 then .[-1] += 1
          else (.[0:-1] | bump) + [0]
          end;
        ($installed | parts) as $previous
        | if ($source | parts) > $previous then $source
          else ($previous | bump | join("."))
          end
      '
    }

    pack() {
      local name=$1 source=$2 key="$keys/$1.pem"
      local extension="$work/$name"
      local fingerprint id version installed_version installed_crx crx
      local -a key_flag=()

      # Hash the built files rather than the Nix path or the signed CRX.
      fingerprint=$(nix-hash --type sha256 "$source")
      version=$(jq -er '.version' "$source/manifest.json")
      if [[ -f "$key" ]]; then
        key_flag=("--pack-extension-key=$key")
        id=$(extension_id "$key")
        if [[ -f "$registry/$id.json" ]]; then
          installed_version=$(jq -er '.external_version' "$registry/$id.json")
          installed_crx=$(jq -er '.external_crx' "$registry/$id.json")
          if [[ "$installed_crx" == "$payloads/$name-$id-$installed_version-$fingerprint.crx" && -s "$installed_crx" ]]; then
            printf '%s\n' "$id" > "$extension.id"
            return 0
          fi
          version=$(next_version "$version" "$installed_version")
        fi
      fi

      cp -R -- "$source" "$extension"
      chmod -R u+w "$extension"
      # The signed copy uses the signing key's ID.
      jq --arg version "$version" 'del(.key) | .version = $version' \
        "$source/manifest.json" > "$extension/manifest.json"
      if ! XDG_DATA_HOME="$work" ${browser} \
        --user-data-dir="$work/profile" --pack-extension="$extension" "''${key_flag[@]}" \
        || [[ ! -s "$extension.crx" ]]; then
        printf 'Browser failed to package %s.\n' "$name" >&2
        return 1
      fi
      if [[ ! -f "$key" ]]; then
        chmod 0600 "$extension.pem"
        mv -- "$extension.pem" "$key"
        id=$(extension_id "$key")
      fi

      crx="$payloads/$name-$id-$version-$fingerprint.crx"
      jq -n --arg path "$crx" --arg version "$version" \
        '{external_crx: $path, external_version: $version}' > "$extension.json"
      printf '%s\n' "$id" > "$extension.id"
    }

    publish() {
      local source=$1 destination=$2 temporary="$2.''${work##*/}.tmp"
      "''${privileged[@]}" install -D -m "''${3:-0644}" -- "$source" "$temporary"
      "''${privileged[@]}" mv -fT -- "$temporary" "$destination"
    }

    deploy() {
      local name=$1 extension="$work/$1" id crx previous=""
      read -r id < "$extension.id"

      if [[ -f "$extension.crx" ]]; then
        crx=$(jq -er '.external_crx' "$extension.json")
        publish "$extension.crx" "$crx" "''${2:-0644}"
        publish "$extension.json" "$registry/$id.json"
      fi

      if [[ -f "$payloads/$name.id" ]]; then
        read -r previous < "$payloads/$name.id"
      fi

      if [[ "$previous" == "$id" ]]; then return 0; fi
      if [[ "$previous" =~ ^[a-p]{32}$ ]]; then
        "''${privileged[@]}" rm -f -- "$registry/$previous.json"
      fi
      publish "$extension.id" "$payloads/$name.id"
    }

    pack page-navigation ${pageNavigation}/share/page-navigation
    pack tab-search ${tabSearch}/share/tab-search
    deploy page-navigation
    deploy tab-search

    ${
      if browserLimits != null then
        ''
          ${browserLimits}/bin/browser-limits-rules extension --output "$work/limits-source" >/dev/null
          pack browser-limits "$work/limits-source"
          deploy browser-limits 0600
        ''
      else
        ""
    }
    ${
      if systemRegistry != null then
        "echo 'Chrome extensions installed. Restart Chrome to pick them up.'"
      else
        ""
    }
  '';
}
