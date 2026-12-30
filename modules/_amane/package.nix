{
  pkgs,
  crane,
  source,
}:
let
  inherit (pkgs) lib;
  stdenv = pkgs.stdenvAdapters.useMoldLinker pkgs.stdenv;
  craneLib = (crane.mkLib pkgs).overrideScope (
    _final: _prev: {
      stdenvSelector = _: stdenv;
      mkShell = pkgs.mkShell.override { inherit stdenv; };
    }
  );
  src = lib.fileset.toSource {
    root = source;
    fileset = lib.fileset.unions [
      (source + "/Cargo.toml")
      (source + "/Cargo.lock")
      (source + "/src")
    ];
  };
  runtimeLibraries = with pkgs; [
    vulkan-loader
    wayland
  ];
  buildInputs = with pkgs; [
    fontconfig
    freetype
    expat
    wayland
    libxkbcommon
    libpulseaudio
    linux-pam
  ];
  commonArgs = {
    inherit src buildInputs;
    strictDeps = true;
    cargoVendorDir = craneLib.vendorCargoDeps { inherit src; };
    nativeBuildInputs = [ pkgs.pkg-config ];
    LIBRARY_PATH = lib.makeLibraryPath [ pkgs.linux-pam ];
  };
  binary = craneLib.buildPackage (
    commonArgs
    // {
      AMANE_PCI_IDS = "${pkgs.hwdata}/share/hwdata/pci.ids";
      cargoArtifacts = craneLib.buildDepsOnly commonArgs;
      # A test child can briefly inherit the thumbnail cache lock.
      cargoTestExtraArgs = "-- --test-threads=1";
      preCheck = ''
        export LD_LIBRARY_PATH="${
          lib.makeLibraryPath [ pkgs.wayland ]
        }''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
      '';
    }
  );
  cargoTarget = lib.toUpper (
    builtins.replaceStrings [ "-" ] [ "_" ] stdenv.hostPlatform.rust.rustcTarget
  );
in
{
  wrap =
    useMesaIcds:
    pkgs.runCommand "amane_shell-${binary.version}"
      {
        nativeBuildInputs = [ pkgs.makeWrapper ];
        meta = {
          mainProgram = "amane_shell";
          platforms = lib.platforms.linux;
        };
      }
      ''
        makeWrapper ${binary}/bin/amane_shell "$out/libexec/amane_shell" \
          --prefix LD_LIBRARY_PATH : ${lib.makeLibraryPath runtimeLibraries} \
          --prefix PATH : ${
            lib.makeBinPath [
              pkgs.iproute2
              pkgs.wireplumber
              pkgs.brightnessctl
            ]
          }${lib.optionalString useMesaIcds " \\\n          --prefix VK_ADD_DRIVER_FILES : ${pkgs.mesa}/share/vulkan/icd.d"}

        mkdir -p "$out/bin" "$out/lib/systemd/user"
        cat > "$out/bin/amane_shell" <<EOF
        #!${pkgs.runtimeShell}
        local_build="\$HOME/.local/state/nixed/amane/release/libexec/amane_shell"
        if [ -x "\$local_build" ]; then
          exec "\$local_build" "\$@"
        fi
        exec "$out/libexec/amane_shell" "\$@"
        EOF
        chmod +x "$out/bin/amane_shell"
        substitute ${source}/amane.service "$out/lib/systemd/user/amane.service" --subst-var-by out "$out"
      '';

  devShell = craneLib.devShell {
    inputsFrom = [ binary ];
    packages = [ pkgs.mold ];
    "CARGO_TARGET_${cargoTarget}_LINKER" = "${stdenv.cc}/bin/cc";
  };
}
