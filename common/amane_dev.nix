{ pkgs }:
let
  buildLibraries = pkgs.amane.buildInputs;
  runtimeLibraries = buildLibraries ++ [
    pkgs.vulkan-loader
    pkgs.libglvnd
  ];
in
pkgs.writeShellScriptBin "amane_dev_exec" ''
  export PKG_CONFIG_PATH="${
    pkgs.lib.makeSearchPathOutput "dev" "lib/pkgconfig" buildLibraries
  }''${PKG_CONFIG_PATH:+:$PKG_CONFIG_PATH}"
  export LIBRARY_PATH="${pkgs.lib.makeLibraryPath buildLibraries}''${LIBRARY_PATH:+:$LIBRARY_PATH}"
  export LD_LIBRARY_PATH="${pkgs.lib.makeLibraryPath runtimeLibraries}''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
  exec ${pkgs.coreutils}/bin/env "$@"
''
