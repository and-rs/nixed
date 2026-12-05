{
  stdenvNoCC,
  callPackage,
  name,
  version,
}:
let
  browser = callPackage ./build.nix { };
in
stdenvNoCC.mkDerivation {
  pname = "${name}-extension";
  inherit version;
  dontUnpack = true;
  dontBuild = true;
  installPhase = ''
    runHook preInstall
    mkdir -p "$out/share/${name}"
    cp -R ${browser}/extensions/${name}/src/. "$out/share/${name}/"
    runHook postInstall
  '';
}
