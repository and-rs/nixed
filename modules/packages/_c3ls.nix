{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
}:

let
  version = "1.4.17";
  sources = {
    x86_64-linux = {
      name = "c3ls-linux-x86_64.tar.gz";
      hash = "sha256-WZid6A3flKx+nNv28/ioKY1Qmcvysu1/La2sWHaBbYM=";
    };
    aarch64-linux = {
      name = "c3ls-linux-aarch64.tar.gz";
      hash = "sha256-mc5SorTDX13RIK0JQmW0KTiFPyX/cm6UmrV+DWxcKis=";
    };
    aarch64-darwin = {
      name = "c3ls-macos-aarch64.tar.gz";
      hash = "sha256-qIjpzPPmNhG43TAcbpySVm3QDheuP+6IwQBPypqqLY8=";
    };
    x86_64-darwin = {
      name = "c3ls-macos-x86_64.tar.gz";
      hash = "sha256-Ma1PPuHbJgCWamepMPsKxXFf6AX7fYJpnqTpTpuBMVg=";
    };
  };
  source =
    sources.${stdenv.hostPlatform.system}
      or (throw "Unsupported system for c3ls: ${stdenv.hostPlatform.system}");
in
stdenv.mkDerivation {
  pname = "c3ls";
  inherit version;

  src = fetchurl {
    url = "https://github.com/c3lang/c3ls/releases/download/v${version}/${source.name}";
    inherit (source) hash;
  };

  sourceRoot = ".";

  nativeBuildInputs = lib.optionals stdenv.hostPlatform.isLinux [
    autoPatchelfHook
  ];

  dontConfigure = true;
  dontBuild = true;

  installPhase = ''
    runHook preInstall
    install -Dm755 c3ls "$out/bin/c3ls"
    runHook postInstall
  '';

  meta = {
    description = "Official language server and formatter for the C3 programming language";
    homepage = "https://github.com/c3lang/c3ls";
    license = lib.licenses.mit;
    mainProgram = "c3ls";
    platforms = builtins.attrNames sources;
  };
}
