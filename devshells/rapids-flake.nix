{ pkgs, pkgsUnfree }:

pkgs.mkShell {
  name = "rapids-devshell";
  packages = with pkgs; [
    python3Packages.jupyterlab
    nodejs
    yarn
    bun
    pnpm
  ] ++ (with pkgsUnfree; [
    cudaPackages.cudatoolkit
    cudaPackages.cuda_nvcc
  ]);
  shellHook = ''
    # nix-ld (modules/core/packages.nix) only covers a pip-installed
    # wheel's *own* initial dynamic loading. RAPIDS' native libs
    # then dlopen() several more .so's themselves from already-
    # running Python (ctypes), which uses plain LD_LIBRARY_PATH
    # instead - confirmed live: `import cudf` got past process
    # startup fine, then failed with "libstdc++.so.6: cannot open
    # shared object file" from inside libcufile's own dlopen call.
    export LD_LIBRARY_PATH="${pkgs.lib.makeLibraryPath [
      pkgs.stdenv.cc.cc.lib
      pkgs.zlib
      pkgs.openssl
      pkgs.curl
      pkgs.ncurses
      pkgs.icu
    ]}:/run/opengl-driver/lib"
  '';
}
