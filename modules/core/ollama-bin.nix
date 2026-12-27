{ lib, stdenvNoCC, fetchurl, zstd, autoPatchelfHook, makeWrapper, stdenv, zlib, xz, bzip2, rocm ? false }:

stdenvNoCC.mkDerivation (finalAttrs: {
  pname = if rocm then "ollama-rocm-bin" else "ollama-cuda-bin";
  version = "0.40.26";

  src = fetchurl {
    url = "https://github.com/ollama/ollama/releases/download/v${finalAttrs.version}/ollama-linux-amd64.tar.zst";
    sha256 = "af4d3fd9162092b20626fcf1c28903d45fffe4b32a58a10343121467122a802d";
  };

  rocmSrc = lib.optionalString rocm (fetchurl {
    url = "https://github.com/ollama/ollama/releases/download/v${finalAttrs.version}/ollama-linux-amd64-rocm.tar.zst";
    sha256 = "989e254f25f70c16662db7b0119b919900c4b1a693c8bc83de38e0fcf935ea30";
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
