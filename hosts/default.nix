{ config, lib, pkgs, modulesPath, machine, ... }:
let
  inherit (machine) cpu mode mounts portable panel;
  # Installation-specific policy must never follow a battery or a GPU.
  victus = mounts."/" == "250d006f-e9c4-4e78-beaa-e14230329b51";
  workstation = mounts."/" == "7eada3ee-25f2-4045-b1ae-0e430ad1df74";
  prime = builtins.elem mode [ "prime" "prime-amd" ];
  primary = if mode == "prime-amd" then "amd" else "intel";
  cuda = prime || mode == "nvidia";
  amd = builtins.elem mode [ "radeon" "apu-amd" ];
  intel = mode == "intel";
  gpu = if cuda then "nvidia" else if amd then "amd" else if intel then "intel" else null;
  fs = name: type: { device = "/dev/disk/by-uuid/${mounts.${name}}"; fsType = type; };
in {
  imports = [
    (modulesPath + "/installer/scan/not-detected.nix")
    ../modules/core
    ../modules/desktop
    ../modules/hardware/rtl-sdr.nix
    ../modules/hardware/npu.nix
  ] ++ lib.optional workstation ./kwallet.nix
    ++ lib.optional victus ../modules/hardware/windows-bt-sync.nix
    ++ lib.optional amd ../modules/hardware/amdgpu.nix
    ++ lib.optional cuda ../modules/hardware/nvidia-prime.nix
    ++ lib.optional machine.backlight ../modules/hardware/backlight.nix;

  assertions = [
    { assertion = !workstation || (mounts."/boot" == "F02C-D2FB" &&
        mounts."/home" == "d673cc3b-502d-4051-8569-19d91f8dd6a3");
      message = "Comprueba los UUID de /boot y /home de la instalación de escritorio."; }
    { assertion = !victus || (mounts."/boot" == "8602-B7A8" && mounts."/home" == null);
      message = "Comprueba el montaje EFI y la raíz de la instalación Victus."; }
  ];

  nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";
  hardware.cpu.${cpu}.updateMicrocode = lib.mkDefault config.hardware.enableRedistributableFirmware;
  boot.initrd.availableKernelModules = [ "xhci_pci" "nvme" "usb_storage" "sd_mod" "ahci" "usbhid" ]
    ++ lib.optional machine.cardReader "rtsx_pci_sdmmc";
  boot.kernelModules = lib.optional (cpu == "intel") "kvm-intel"
    ++ lib.optional (cpu == "amd") "kvm-amd";
  boot.kernelPackages = lib.mkIf workstation pkgs.linuxPackages_latest;
  fileSystems = {
    "/" = fs "/" "ext4";
    "/boot" = fs "/boot" "vfat" // { options = [ "fmask=0022" "dmask=0022" ]; };
  } // lib.optionalAttrs (mounts."/home" != null) { "/home" = fs "/home" "ext4"; }
    // lib.optionalAttrs victus {
      "/mnt/winC" = {
        device = "/dev/disk/by-uuid/9E7EABFF7EABCE79";
        fsType = "ntfs3";
        options = [ "ro" "nofail" ];
      };
    };

  hardwareProfile.gpu = {
    mode = if prime then "hybrid" else if intel || mode == "apu-amd" then "integrated"
      else if gpu != null then "discrete" else "unknown";
    integratedVendor = if prime || intel then primary else if mode == "apu-amd" then "amd" else null;
    discreteVendor = if cuda || mode == "radeon" then gpu else null;
    displayVendor = if prime then primary else gpu;
    computeVendor = gpu;
    computeBackend = if cuda then "cuda" else if amd then "rocm" else if intel then "intel" else null;
    offload = if prime then "prime" else null;
  };
  hardware.graphics.enable = lib.mkIf intel true;
  desktop.greeter.output = lib.mkIf (panel != null) panel;
  services.upower.enable = lib.mkIf machine.battery true;
  zramSwap.enable = lib.mkIf portable true;
  nix.settings = lib.mkIf portable { max-jobs = 2; cores = 4; };
  boot.extraModprobeConfig = lib.mkIf machine.mt7921 "options mt7921_common disable_clc=1";

  # Keep the existing Victus casting rules and credential store installation-local.
  environment.systemPackages = lib.optional victus pkgs.keepassxc;
  networking.firewall = lib.mkIf victus {
    allowedTCPPorts = [ 7236 ];
    allowedUDPPortRanges = [{ from = 32768; to = 60999; }];
  };
  services.pipewire = {
    enable = true;
    pulse.enable = true;
    wireplumber.extraConfig = lib.mkIf victus {
      "51-no-node-suspend"."wireplumber.profiles".main."hooks.node.suspend" = "disabled";
    };
  };
  networking.hostName = "nanixos";
  time.timeZone = "America/Santiago";
  i18n.defaultLocale = "es_CL.UTF-8";
  console = { font = "Lat2-Terminus16"; keyMap = "la-latin1"; useXkbConfig = false; };
  system.stateVersion = "25.11";
}
