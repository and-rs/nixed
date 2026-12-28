{
  pkgs,
  crane,
  source,
  palette,
  paletteScript,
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
  theme = import ./theme.nix { inherit pkgs palette paletteScript; };
  useDefaultTheme = ''
    if [ -z "''${AMANE_THEME+x}" ] && [ ! -e "''${XDG_CONFIG_HOME:-$HOME/.config}/amane/theme.json" ]; then
      export AMANE_THEME=${theme}
    fi
  '';
in
{
  wrap =
    useMesaIcds:
    pkgs.runCommand "amane_shell-${binary.version}"
      {
        nativeBuildInputs = [ pkgs.makeWrapper ];
        meta = {
          mainProgram = "amane_shell_release";
          platforms = lib.platforms.linux;
        };
      }
      ''
        makeWrapper ${binary}/bin/amane_shell "$out/libexec/amane_shell" \
          --prefix LD_LIBRARY_PATH : ${lib.makeLibraryPath runtimeLibraries} \
          --prefix PATH : ${
            lib.makeBinPath [
              pkgs.wireplumber
              pkgs.brightnessctl
            ]
          } \
          --run ${lib.escapeShellArg useDefaultTheme}${lib.optionalString useMesaIcds " --prefix VK_ADD_DRIVER_FILES : ${pkgs.mesa}/share/vulkan/icd.d"}

        mkdir -p "$out/bin" "$out/lib/systemd/user" "$out/share/systemd/user"
        cat > "$out/bin/amane_shell_release" <<EOF
        #!${pkgs.runtimeShell}
        local_build="\$HOME/.local/state/nixed/amane/release/libexec/amane_shell"
        if [ -x "\$local_build" ]; then
          exec "\$local_build" "\$@"
        fi
        exec "$out/libexec/amane_shell" "\$@"
        EOF
        cat > "$out/bin/amane_shell" <<EOF
        #!${pkgs.runtimeShell}
        set -e
        if [ "\$#" -eq 0 ]; then
          systemctl --user import-environment WAYLAND_DISPLAY NIRI_SOCKET
          exec systemctl --user start amane.service
        fi
        exec "$out/bin/amane_shell_release" "\$@"
        EOF
        chmod +x "$out/bin/amane_shell" "$out/bin/amane_shell_release"
        substitute ${source}/amane.service "$out/lib/systemd/user/amane.service" --subst-var-by out "$out"
        ln -s "$out/lib/systemd/user/amane.service" "$out/share/systemd/user/amane.service"
      '';

  devShell = craneLib.devShell {
    inputsFrom = [ binary ];
    packages = [ pkgs.mold ];
    "CARGO_TARGET_${cargoTarget}_LINKER" = "${stdenv.cc}/bin/cc";
  };
}
