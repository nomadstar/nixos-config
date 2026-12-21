{ pkgs }:
let
  classifyLib = builtins.readFile ./gpu-classify.sh;
  detectGpu = pkgs.writeShellApplication {
    name = "detect-gpu";
    runtimeInputs = [ pkgs.pciutils pkgs.jq ];
    text = classifyLib + "\n" + builtins.readFile ./detect-gpu.sh;
  };
  detector = pkgs.runCommand "hardware-detector" {} ''
    mkdir -p "$out"
    cp ${./detect_hardware.py} "$out/detect_hardware.py"
    cp ${./npu-models.json} "$out/npu-models.json"
  '';
in {
  inherit detectGpu;
  detectHardware = pkgs.writeShellApplication {
    name = "detect-hardware";
    runtimeInputs = [ detectGpu pkgs.util-linux ];
    text = ''exec ${pkgs.python3}/bin/python3 ${detector}/detect_hardware.py "$@"'';
  };
  detectGpuSelftest = pkgs.writeShellApplication {
    name = "detect-gpu-selftest";
    text = classifyLib + "\n" + builtins.readFile ./gpu-classify-test.sh;
  };
}
