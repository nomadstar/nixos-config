{ lib, ... }:

with lib;

let
  # Shared vendor enum, reused below instead of repeating the same string
  # list on every option.
  vendorEnum = types.enum [ "amd" "nvidia" "intel" ];
in
{
  # Generated from the local hardware inventory before evaluation.
  options.hardwareProfile.gpu = {
    mode = mkOption {
      type = types.enum [ "integrated" "discrete" "hybrid" "unknown" ];
      default = "unknown";
      description = ''
        Integrated graphics, a discrete card, a hybrid offload pair,
        or an unconfigured adapter in basic mode.
      '';
    };

    integratedVendor = mkOption {
      type = types.nullOr vendorEnum;
      default = null;
      description = "Vendor of the integrated GPU, if any.";
    };

    discreteVendor = mkOption {
      type = types.nullOr vendorEnum;
      default = null;
      description = "Vendor of the discrete GPU, if any.";
    };

    displayVendor = mkOption {
      type = types.nullOr vendorEnum;
      default = null;
      description = "Vendor actually driving the desktop/display - not necessarily the same as computeVendor.";
    };

    computeVendor = mkOption {
      type = types.nullOr vendorEnum;
      default = null;
      description = "Vendor targeted for GPU compute (ROCm/CUDA/...) - not necessarily the same as displayVendor.";
    };

    computeBackend = mkOption {
      type = types.nullOr (types.enum [ "rocm" "cuda" "intel" ]);
      default = null;
      description = "Compute backend matching computeVendor. Null disables GPU inference.";
    };

    offload = mkOption {
      type = types.nullOr (types.enum [ "prime" ]);
      default = null;
      description = ''
        Display-offload mechanism from the integrated to the discrete GPU,
        if any. Only ever "prime" (NVIDIA PRIME, see
        modules/hardware/nvidia-prime.nix) - Mesa/DRI_PRIME for an Intel+
        AMD hybrid is a different mechanism and isn't implemented in this
        repo yet, so that case is left null here rather than reusing
        "prime" for it.
      '';
    };
  };
}
