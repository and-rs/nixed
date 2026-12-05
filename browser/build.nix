{
  lib,
  stdenvNoCC,
  fetchurl,
  biome,
  bun,
  typescript,
}:
let
  npmTarball =
    name: version: hash:
    fetchurl {
      url = "https://registry.npmjs.org/${name}/-/${baseNameOf name}-${version}.tgz";
      inherit hash;
    };
  types = {
    "@types/chrome" =
      npmTarball "@types/chrome" "0.3.10"
        "sha512-hDbSZEGS5M89m2NiUliZNYjaLE9f2cKuJnjlk3gVMwtvTNvPA3xm3K8t0Pa6V5X9xsrvqJz3A5lGqUdaccoslw==";
    "@types/har-format" =
      npmTarball "@types/har-format" "1.2.16"
        "sha512-fluxdy7ryD3MV6h8pTfTYpy/xQzCFC7m89nOH9y94cNqJ1mDIDPut7MnRHI3F6qRmh/cT2fUjG1MLdCNb4hE9A==";
    "@types/node" =
      npmTarball "@types/node" "24.19.4"
        "sha512-s04odlR3ksJrLu7QLi+pddkWLD0RmSbcP9KuWn2/ozQKAp/YgwBC/6x9kJj8yAzZnGPfxePm7zm7nysVPCRagw==";
    undici-types =
      npmTarball "undici-types" "7.24.0"
        "sha512-1beJCk3fcUtxAHf19TmrEd0yF3Co7El8fJvlSufm9EQNMKVR9H5XiamszDDt/FwinyUQPHpL2w8u9ZL8i8RtVg==";
  };
in
stdenvNoCC.mkDerivation {
  pname = "browser-tools";
  version = "1.0.0";
  src = lib.fileset.toSource {
    root = ../.;
    fileset = lib.fileset.unions [
      ../biome.json
      ../tsconfig.browser.json
      ./.
    ];
  };
  nativeBuildInputs = [
    biome
    bun
    typescript
  ];
  buildPhase = ''
    runHook preBuild
    ${lib.concatStringsSep "\n" (
      lib.mapAttrsToList (name: source: ''
        mkdir -p node_modules/${name}
        tar -xzf ${source} -C node_modules/${name} --strip-components=1
      '') types
    )}

    biome ci .
    if [ -n "$(find browser \( -name '*.js' -o -name '*.mjs' -o -name '*.cjs' \) -print -quit)" ]; then
      echo "Use TypeScript for browser scripts and tests" >&2
      exit 1
    fi
    for directory in browser/*/; do
      extension="$(basename "$directory")"
      if [ "$extension" = browser-theme ]; then continue; fi
      source="$directory/src"
      test -d "$source"
      test -f "$source/manifest.json"
      test -d "$source/js"
      test -f "browser/$extension/$extension.test.ts"
      mkdir -p "build/browser/$extension/src"
      cp -R "$source/." "build/browser/$extension/src/"
      find "build/browser/$extension/src" -name '*.ts' -delete
    done
    tsc -p tsconfig.browser.json --outDir build
    runHook postBuild
  '';
  doCheck = true;
  checkPhase = ''
    runHook preCheck
    bun test ./build
    runHook postCheck
  '';
  installPhase = ''
    runHook preInstall
    mkdir -p "$out/browser"
    for directory in browser/*/; do
      extension="$(basename "$directory")"
      if [ "$extension" = browser-theme ]; then continue; fi
      mkdir -p "$out/browser/$extension"
      cp -R "build/browser/$extension/src" "$out/browser/$extension/"
    done
    mkdir -p "$out/browser/browser-theme"
    cp build/browser/browser-theme/browser-theme.js "$out/browser/browser-theme/"
    cp build/browser/atomic-text.js "$out/browser/"
    cp build/browser/browser-limits/rules.js "$out/browser/browser-limits/"
    runHook postInstall
  '';
}
