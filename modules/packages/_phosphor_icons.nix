{
  lib,
  stdenvNoCC,
  fetchFromGitHub,
}:
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "phosphor-icons";
  version = "2.1.2";

  src = fetchFromGitHub {
    owner = "phosphor-icons";
    repo = "web";
    tag = "v${finalAttrs.version}";
    hash = "sha256-96ivFjm0cBhqDKNB50klM7D3fevt8X9Zzm82KkJKMtU=";
  };

  installPhase = ''
    runHook preInstall
    install -Dm644 src/*/*.ttf -t "$out/share/fonts/truetype/phosphor-icons"
    install -Dm644 LICENSE "$out/share/licenses/phosphor-icons/LICENSE"
    runHook postInstall
  '';

  meta = {
    description = "Flexible icon family font (Phosphor Icons)";
    homepage = "https://phosphoricons.com";
    license = lib.licenses.mit;
    platforms = lib.platforms.all;
  };
})
