{ pkgs }:
let
  inherit (import ./inference.nix) id contextWindow;
  # Strata v0.2.31 の配布フィードが指定する Linux HIP 版（gfx1101 を含む）。
  archive = pkgs.fetchurl {
    name = "strata-q4-lite.tar.gz";
    url = "https://github.com/Niko1221/Strata/releases/download/v0.2.30/strata-q4-lite-0.1.79-linux-x86_64-hip-rx7900.tar.gz";
    hash = "sha256-+HNU/OhnNN4JFGdfEB+ayE+Ak4/1dRgnfB2Q4dSfLiM=";
  };
  engine = pkgs.runCommand "strata-q4-lite-0.1.79" { nativeBuildInputs = [ pkgs.patchelf ]; } ''
    mkdir -p "$out"
    tar -xf ${archive} -C "$out"
    patchelf --set-interpreter ${pkgs.stdenv.cc.bintools.dynamicLinker} "$out/strata-q4-lite"
  '';
  source = pkgs.fetchurl {
    name = "strata.tar.gz";
    url = "https://codeload.github.com/Niko1221/Strata/tar.gz/53f58154dc32c889d34be7ccd2a0985fc4fa97c7";
    hash = "sha256-RtatNH3x2hwofyu9u4ugf9GaWdynLc0EervRnao/ZEE=";
  };
  terminal = pkgs.runCommand "strata-terminal-0.2.31" { } ''
    mkdir -p "$out"
    tar -xf ${source} -C "$out" --strip-components=2 --wildcards '*/terminal/*'
  '';
  python = pkgs.python3.withPackages (p: with p; [
    numpy jinja2 regex pyyaml tqdm requests psutil zstandard
  ]);
  modelFile = name: sha256: pkgs.fetchurl {
    url = "https://huggingface.co/strata-engine/Qwen4-35B-A3B-Strata/resolve/7075570aadec5c33168c9295521d032bc2b83c48/${name}";
    inherit sha256;
  };
  # モデル種別の判定に使われる配布元のファイル名を維持する。
  weights = pkgs.linkFarm "qwen4-compact" (
    pkgs.lib.mapAttrs modelFile {
      "Qwen4-35B-A3B-Compact.strata" = "57bd0ebba1813cbbc0677803fe63ea35a09bb6131273da765a8a2dde979a4829";
      "Qwen4-35B-A3B-PLE-Q4.gguf" = "2d98fe1c307fa80497dfc5e10ac47afddee0154a210f420431fe51831cda2c60";
    }
  );
  tokenizer = pkgs.runCommand "qwen4-tokenizer" { } ''
    mkdir hf
    ln -s ${modelFile "tokenizer/tokenizer.json" "acfb8b5f1aefe5b6705cb33f4bd82e0525efcd6c26658f26a15397696983262e"} hf/tokenizer.json
    ln -s ${modelFile "tokenizer/chat_template.jinja" "33d8fe1cbc49b3320af4afe54b00b9cb14dbf26745e2284fa601bbf46eb958e0"} hf/chat_template.jinja
    PYTHONPATH=${terminal}/tools ${python}/bin/python3 -B -c \
      'import strata_tokenizer, sys; strata_tokenizer.extract_hf("hf", sys.argv[1], pre="qwen35")' "$out"
  '';
  config = pkgs.writeText "strata.json" (builtins.toJSON {
    exe = "${engine}/strata-q4-lite";
    cwd = "/tmp";
    backend = "hip";
    arch = "qwen4exp_q4_lite";
    model_name = id;
    tokenizer = "${tokenizer}/tokenizer";
    lib_dirs = [ "${engine}" "${pkgs.stdenv.cc.cc.lib}/lib" ];
    args = [
      "--model" "${weights}/Qwen4-35B-A3B-Compact.strata"
      "--ple-gguf" "${weights}/Qwen4-35B-A3B-PLE-Q4.gguf"
      "--max-ctx" (toString contextWindow)
    ];
  });
in
pkgs.writeShellScript "strata-server" ''
  export HIPBLASLT_TENSILE_LIBPATH=${engine}/hipblaslt/library
  export ROCBLAS_TENSILE_LIBPATH=${engine}/rocblas/library
  exec ${python}/bin/python3 -B ${terminal}/serve/server.py \
    --engine strata --config ${config} --offline --lazy --idle-unload 600 \
    --host 127.0.0.1 --port 8081
''
