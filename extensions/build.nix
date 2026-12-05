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
      ../common/browsing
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
    for extension in browsing page-navigation tab-search; do
      source="extensions/$extension/src"
      if [ -n "$(find "$source" \( -name '*.js' -o -name '*.mjs' -o -name '*.cjs' \) -print -quit)" ]; then
        echo "Use TypeScript for extension scripts in $source" >&2
        exit 1
      fi
      mkdir -p "build/extensions/$extension/src"
      cp -R "$source/." "build/extensions/$extension/src/"
      find "build/extensions/$extension/src" -name '*.ts' -delete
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
    mkdir -p "$out/extensions" "$out/common/browsing"
    for extension in browsing page-navigation tab-search; do
      mkdir -p "$out/extensions/$extension"
      cp -R "build/extensions/$extension/src" "$out/extensions/$extension/"
    done
    mkdir -p "$out/extensions/browser-theme"
    cp build/extensions/browser-theme/browser-theme.js "$out/extensions/browser-theme/"
    cp build/extensions/atomic-text.js "$out/extensions/"
    cp build/common/browsing/rules.js "$out/common/browsing/"
    runHook postInstall
  '';
}
