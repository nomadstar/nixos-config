{ machine, lib, pkgs, ... }:
let
  intel = builtins.elem "intel" machine.npus;
  amd = builtins.elem "amd" machine.npus;
in {
  hardware.cpu.intel.npu.enable = intel;
  boot.kernelModules = lib.optional amd "amdxdna" ++ lib.optional intel "intel_vpu";
  hardware.firmware = lib.optional amd pkgs.linux-firmware;
  environment.systemPackages = lib.optional (amd || intel) (pkgs.writeShellApplication {
    name = "npu-info";
    runtimeInputs = [ pkgs.pciutils ];
    text = ''
      shopt -s nullglob
      nodes=(/sys/class/accel/accel[0-9]*)
      if (( ''${#nodes[@]} == 0 )); then
        echo "No se detectaron nodos de aceleración. Revisa firmware y controlador." >&2
        exit 1
      fi
      for node in "''${nodes[@]}"; do
        echo "/dev/accel/$(basename "$node")"
        device=$(realpath "$node/device")
        if [[ -e "$device/vendor" ]]; then
          lspci -nnk -s "$(basename "$device")"
        fi
      done
    '';
  });
  users.users.nanixtus.extraGroups = lib.optional (amd || intel) "render";
}
