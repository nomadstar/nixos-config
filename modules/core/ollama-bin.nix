{ lib, stdenvNoCC, fetchurl, zstd, autoPatchelfHook, makeWrapper, stdenv, zlib, xz, bzip2, rocm ? false }:

stdenvNoCC.mkDerivation (finalAttrs: {
  pname = if rocm then "ollama-rocm-bin" else "ollama-cuda-bin";
  version = "0.40.24";

  src = fetchurl {
    url = "https://github.com/ollama/ollama/releases/download/v${finalAttrs.version}/ollama-linux-amd64.tar.zst";
    sha256 = "0c19ca9dd31b1c942442ddbe2eb901a9961ee55d127e3d0828f34cb4beef2245";
  };

  rocmSrc = lib.optionalString rocm (fetchurl {
    url = "https://github.com/ollama/ollama/releases/download/v${finalAttrs.version}/ollama-linux-amd64-rocm.tar.zst";
    sha256 = "bf9e8b80f536ad40a653a9bb02179c094f804831aa5f364e1dd6817028d17a46";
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
