{ lib, stdenvNoCC, fetchurl, zstd, autoPatchelfHook, makeWrapper, stdenv, zlib, xz, bzip2, rocm ? false }:

stdenvNoCC.mkDerivation (finalAttrs: {
  pname = if rocm then "ollama-rocm-bin" else "ollama-cuda-bin";
  version = "0.40.25";

  src = fetchurl {
    url = "https://github.com/ollama/ollama/releases/download/v${finalAttrs.version}/ollama-linux-amd64.tar.zst";
    sha256 = "48dae470e2cf4a5d42d36dcf8a9364facef4bd277bf2a7a5e7518a9991d4ef99";
  };

  rocmSrc = lib.optionalString rocm (fetchurl {
    url = "https://github.com/ollama/ollama/releases/download/v${finalAttrs.version}/ollama-linux-amd64-rocm.tar.zst";
    sha256 = "7f2078a8515bfb6f01a272469e012e602ac6957e05c4b136e44c755f5ad5b265";
  });

  nativeBuildInputs = [ zstd autoPatchelfHook makeWrapper ];
  buildInputs = [ stdenv.cc.cc.lib zlib ] ++ lib.optionals rocm [ xz bzip2 zstd ];
  # The running NVIDIA driver supplies these libraries.
  autoPatchelfIgnoreMissingDeps = [ "libcuda.so.1" "libnvidia-ml.so.1" ];
  dontStrip = true;
  dontUnpack = true;
  installPhase = ''
    runHook preInstall
    mkdir -p "$out"
    tar --exclude="*/vulkan" ${lib.optionalString rocm "--exclude='*/cuda_*'"} --zstd -xf "$src" -C "$out"
    ${lib.optionalString rocm ''tar --zstd -xf "$rocmSrc" -C "$out"''}
    wrapProgram "$out/bin/ollama" --prefix LD_LIBRARY_PATH : /run/opengl-driver/lib
    runHook postInstall
  '';

  meta = {
    mainProgram = "ollama";
    platforms = [ "x86_64-linux" ];
    license = lib.licenses.unfreeRedistributable;
  };
})
