{ pkgs, comfyui-nix, system }:

# ComfyUI with ROCm acceleration for the desktop's AMD Radeon GPU.
# Runtime data (models, custom nodes, inputs, and outputs) remains
# writable outside the Nix store under ~/.config/comfy-ui.
pkgs.mkShell {
  name = "comfyui-rocm-shell";
  packages = [ comfyui-nix.packages.${system}.rocm ];
  shellHook = ''
    echo "ComfyUI ROCm shell ready; run: comfy-ui --open"
  '';
}
