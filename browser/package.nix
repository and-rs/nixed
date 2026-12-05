{
  stdenvNoCC,
  callPackage,
  name,
}:
let
  browser = callPackage ./build.nix { };
  manifest = builtins.fromJSON (builtins.readFile (./. + "/${name}/src/manifest.json"));
in
stdenvNoCC.mkDerivation {
  pname = "${name}-extension";
  inherit (manifest) version;
  dontUnpack = true;
  dontBuild = true;
  installPhase = ''
    runHook preInstall
    mkdir -p "$out/share/${name}"
    cp -R ${browser}/browser/${name}/src/. "$out/share/${name}/"
    runHook postInstall
  '';
}
