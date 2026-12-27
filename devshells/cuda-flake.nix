{ pkgs, pkgsUnfree }:

pkgs.mkShell {
  packages = with pkgsUnfree.cudaPackages; [ cudatoolkit cuda_nvcc ];
}
