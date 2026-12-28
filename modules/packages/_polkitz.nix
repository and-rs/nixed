{
  craneLib,
  src,
  lib,
  stdenv,
  pkg-config,
  makeWrapper,
  gettext,
  libxkbcommon,
  wayland,
  vulkan-loader,
  libGL,
  polkit,
  libiconv,
  makeFontsConf,
  dejavu_fonts,
}:
craneLib.buildPackage {
  inherit src;
  strictDeps = true;

  nativeBuildInputs = [
    pkg-config
    makeWrapper
    gettext
  ];

  buildInputs = lib.optionals stdenv.hostPlatform.isDarwin [
    libiconv
  ];

  # Grab nixpkgs's patched polkit-agent-helper-1 path from libpolkit-agent-1.so.
  preBuild = ''
    export POLKIT_AGENT_HELPER_PATH="$(strings ${polkit.out}/lib/libpolkit-agent-1.so | grep "polkit-agent-helper-1")"
    export POLKITZ_DEFAULT_LOCALE_DIR="$out/share/locale"
  '';

  preCheck = ''
    export FONTCONFIG_FILE=${makeFontsConf { fontDirectories = [ dejavu_fonts ]; }}
  '';

  postInstall = ''
    install -Dm644 LICENSE "$out/share/licenses/polkitz/LICENSE"
    for catalog in po/*.po; do
      locale="$(basename "$catalog" .po)"
      mkdir -p "$out/share/locale/$locale/LC_MESSAGES"
      msgfmt "$catalog" -o "$out/share/locale/$locale/LC_MESSAGES/polkitz.mo"
    done
    wrapProgram "$out/bin/polkitz" \
      --prefix LD_LIBRARY_PATH : ${
        lib.makeLibraryPath [
          libxkbcommon
          wayland
          vulkan-loader
          libGL
        ]
      }
  '';

  meta = {
    description = "Polkit authentication agent written with Iced";
    homepage = "https://github.com/and-rs/polkitz";
    license = lib.licenses.asl20;
    mainProgram = "polkitz";
    inherit (polkit.meta) platforms;
  };
}
