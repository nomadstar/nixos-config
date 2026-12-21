{ pkgs, ... }:
let tools = import ./tools.nix { inherit pkgs; };
in {
  environment.systemPackages = [ tools.detectGpu tools.detectHardware tools.detectGpuSelftest ];
}
