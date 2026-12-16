{ lib, stdenvNoCC, fetchurl, zstd, autoPatchelfHook, makeWrapper, stdenv, zlib, xz, bzip2, rocm ? false }:

stdenvNoCC.mkDerivation (finalAttrs: {
  pname = if rocm then "ollama-rocm-bin" else "ollama-cuda-bin";
  version = "0.40.22";

  src = fetchurl {
    url = "https://github.com/ollama/ollama/releases/download/v${finalAttrs.version}/ollama-linux-amd64.tar.zst";
    sha256 = "6145ff43ff5238ad5ff4ddec271f45ab87e6f068dd6be8c288b95417e78c4bc2";
  };

  rocmSrc = lib.optionalString rocm (fetchurl {
    url = "https://github.com/ollama/ollama/releases/download/v${finalAttrs.version}/ollama-linux-amd64-rocm.tar.zst";
    sha256 = "4d05626988f4cb62d0e5076f67c8760f4ac6e77ffcda538cae16bcf1219a605f";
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
