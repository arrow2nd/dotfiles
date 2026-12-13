{ config, inputs, lib, pkgs, ... }:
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
  orca = inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.orca;
  homeDir = config.home.homeDirectory;
  orcaServePath = lib.concatStringsSep ":" [
    "${homeDir}/.local/bin"
    "${homeDir}/.local/share/mise/shims"
    "${homeDir}/.deno/bin"
    "${homeDir}/go/bin"
    "${homeDir}/.cargo/bin"
    "/run/wrappers/bin"
    "${homeDir}/.nix-profile/bin"
    "/nix/profile/bin"
    "${homeDir}/.local/state/nix/profile/bin"
    "/etc/profiles/per-user/${config.home.username}/bin"
    "/nix/var/nix/profiles/default/bin"
    "/run/current-system/sw/bin"
  ];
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

  # ヘッドレス環境のため音声入力依存のツールは入れない（orca は serve で使うため共通に含まれる）
  llmAgents.enableGui = false;

  systemd.user.startServices = "sd-switch";

  # ヘッドレス環境では graphical-session が起動しないため、default.target で secrets のみ常駐させる
  # パスワードレスのデフォルトキーリングが存在する場合は起動直後にアンロックする
  systemd.user.services.gnome-keyring = {
    Unit = {
      Description = "GNOME Keyring daemon (secrets)";
      After = [ "dbus.socket" ];
      Requires = [ "dbus.socket" ];
    };
    Service = {
      Type = "dbus";
      BusName = "org.freedesktop.secrets";
      ExecStart = "/run/wrappers/bin/gnome-keyring-daemon --replace --foreground --components=secrets";
      ExecStartPost = "-${lib.getExe' pkgs.glib "gdbus"} call --session --timeout 2 --dest org.freedesktop.secrets --object-path /org/freedesktop/secrets --method org.freedesktop.Secret.Service.Unlock \"['/org/freedesktop/secrets/aliases/default']\"";
      Restart = "on-failure";
      RestartSec = 5;
    };
    Install = {
      WantedBy = [ "default.target" ];
    };
  };

  # devon / Orca Mobile から Tailscale 経由で操作するためのヘッドレス Orca サーバー
  # firewall 側で tailscale0 のみ許可しているため、0.0.0.0 待受でも外部 LAN には露出しない
  systemd.user.services.orca-serve = {
    Unit = {
      Description = "Orca server (orca-ide serve --supervise)";
      After = [
        "dbus.socket"
        "gnome-keyring.service"
      ];
      Wants = [ "gnome-keyring.service" ];
      StartLimitIntervalSec = 900;
      StartLimitBurst = 5;
    };
    Service = {
      Type = "simple";
      ExecStart = lib.escapeShellArgs [
        "${orca}/bin/orca-ide"
        "serve"
        "--supervise"
        "--no-pairing"
        "--port"
        "6768"
        "--bind"
        "0.0.0.0"
        "--refuse-public"
      ];
      Environment = [
        "PATH=${orcaServePath}"
        "ORCA_USER_DATA_PATH=${homeDir}/.config/orca"
        # ヘッドレス環境では XDG_CURRENT_DESKTOP が未設定のため、Electron の safeStorage に
        # libsecret バックエンドを明示する（orca-ide serve の supervisor が Electron 子プロセスへ転送する）
        "ORCA_ELECTRON_ARGS=--password-store=gnome-libsecret"
      ];
      Restart = "on-failure";
      RestartSec = 10;
      TimeoutStopSec = 90;
      # supervisor だけを終了させ、開いているターミナルセッション（terminal daemon）を維持する
      KillMode = "process";
      TasksMax = "infinity";
    };
    Install = {
      WantedBy = [ "default.target" ];
    };
  };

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
    libsecret # secret-tool でヘッドレス keyring の状態確認・管理を行うため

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
