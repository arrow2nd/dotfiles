{ lib, pkgs, ... }:
let
  llamaCppRocm = (pkgs.callPackage ../../pkgs/llama-cpp.nix {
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
  });
in
{
  imports = [
    ../../home/common/lib.nix
    ../../home/common/git.nix
    ../../home/common/gh.nix
    ../../home/common/ssh.nix
    ../../home/common/shell.nix
    ../../home/common/nvim.nix
    ../../home/common/llm-agents.nix
    ../../home/common/dotfiles-symlinks.nix
    ../../home/common/trash-cleanup.nix
  ];

  home.stateVersion = "26.05";
  programs.home-manager.enable = true;
  nixpkgs.config.allowUnfree = true;

  # ヘッドレス環境のため GUI・音声入力依存のツールは入れない
  llmAgents.enableGui = false;

  programs.git.settings = {
    user.email = "44780846+arrow2nd@users.noreply.github.com";
    # ヘッドレス環境で 1Password agent が無いためコミット署名は無効にする
    commit.gpgsign = lib.mkForce false;
  };

  home.packages = with pkgs; [
    fzf
    eza
    fd
    bat
    ripgrep
    jq
    difftastic
    trash-cli
    ghq
    git-wt
    tmux
    yazi
    fastfetch

    go
    python3
    cmake
    gnumake
    pkg-config

    llamaCppRocm
    python3Packages.huggingface-hub
    uv
  ];
}
