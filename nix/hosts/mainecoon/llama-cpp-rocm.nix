# llama-server と手元の CLI で同じ GPU・CPU 向けのビルドを使用する。
pkgs:
(pkgs.callPackage ../../pkgs/llama-cpp.nix {
  package = pkgs.llama-cpp.override {
    rocmSupport = true;
    rocmGpuTargets = [ "gfx1101" ];
  };
}).overrideAttrs (old: {
  cmakeFlags = old.cmakeFlags ++ [
    "-DGGML_AVX=ON"
    "-DGGML_AVX2=ON"
    "-DGGML_FMA=ON"
    "-DGGML_F16C=ON"
    "-DGGML_BMI2=ON"
  ];
})
