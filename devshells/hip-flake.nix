{ pkgs }:

pkgs.mkShell {
  packages = with pkgs.rocmPackages; [ clr hipcc rocminfo rocm-smi ];
  shellHook = "export HIP_PLATFORM=amd";
}
