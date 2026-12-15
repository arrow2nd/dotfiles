{ lib, pkgs, ... }:
let
  inherit (import ./inference.nix) useStrata;
  llamaCppRocm = import ./llama-cpp-rocm.nix pkgs;

  llamaModelsPreset = pkgs.writeText "llama-models-preset.ini" ''
    version = 1

    [Qwen4-35B-A3B-Enpitsu-JA-v2-Q4_K_M]
    fit = off
    ctx-size = 131072
    batch-size = 4096
    ubatch-size = 2048
    parallel = 1
    flash-attn = on
    cache-type-k = q8_0
    cache-type-v = q8_0
    load-mode = mmap
    lazy-mode = on
    override-tensor = per_layer_token_embd=CPU
    cpu-moe = true
    moe-cache-mib = 7680
    no-mmproj-offload = true
    spec-type = draft-mtp
    spec-draft-n-max = 2
    spec-draft-n-ubatch = 512
    temp = 1.0
    top-p = 0.95
    top-k = 20
    min-p = 0.0
    presence-penalty = 0.0

    [Qwen4-35B-A3B-UD-Q4_K_XL]
    fit = off
    ctx-size = 131072
    batch-size = 4096
    ubatch-size = 2048
    parallel = 1
    flash-attn = on
    cache-type-k = q8_0
    cache-type-v = q8_0
    load-mode = mmap
    lazy-mode = on
    override-tensor = per_layer_token_embd=CPU
    cpu-moe = true
    moe-cache-mib = 7680
    no-mmproj-offload = true
    spec-type = draft-mtp
    spec-draft-n-max = 2
    spec-draft-n-ubatch = 512
    lora = /home/arrow2nd/.local/share/llama-loras/qwen4-35b-a3b-multilingual-fix.gguf
    temp = 1.0
    top-p = 0.95
    top-k = 20
    min-p = 0.0

    [Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS]
    fit = off
    ctx-size = 32768
    batch-size = 2048
    ubatch-size = 1024
    parallel = 1
    flash-attn = on
    cache-type-k = q4_0
    cache-type-v = q4_0
    load-mode = mmap
    lazy-mode = on
    override-tensor = per_layer_token_embd=CPU
    no-mmproj-offload = true
    spec-type = draft-mtp
    spec-draft-n-max = 2
    spec-draft-n-ubatch = 512
    lora = /home/arrow2nd/.local/share/llama-loras/qwen4-35b-a3b-multilingual-fix.gguf
    temp = 1.0
    top-p = 0.95
    top-k = 20
    min-p = 0.0
  '';
in
{
  imports = [
    ./orca-access.nix
    ./hardware-configuration.nix
    ../../modules/linux
  ];

  # rootless Docker は必要時に systemctl --user start docker で起動する。
  systemd.user.services.docker.wantedBy = lib.mkForce [ ];

  # Use the systemd-boot EFI boot loader.
  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;
  boot.loader.systemd-boot.configurationLimit = 20;

  # Use latest kernel.
  boot.kernelPackages = pkgs.linuxPackages_latest;

  # NixOS ではディスプレイを使用しないため、接続されている出力をカーネル起動時に無効化する
  # （復旧時や未使用ポート接続時のフォールバックとして consoleblank も残す）
  boot.kernelParams = [
    "consoleblank=60"
    "video=DP-3:d"
    "video=HDMI-A-1:d"
    # 推論プロセスが常駐しない構成では GPU がランタイムサスペンドに入り、
    # 復帰時に SMU が応答せず GPU と再起動処理が停止するため無効化する。
    "amdgpu.runpm=0"
  ];

  # Hardware (AMD Ryzen 7 5700X + Radeon RX 7800 XT / RDNA3 gfx1101)
  hardware.enableRedistributableFirmware = true;

  hardware.graphics.enable = true;
  hardware.amdgpu = {
    initrd.enable = true;
    opencl.enable = true;
  };

  # 自動スリープ・休止を無効化
  systemd.targets = {
    sleep.enable = false;
    suspend.enable = false;
    hibernate.enable = false;
    hybrid-sleep.enable = false;
  };

  # Network
  networking.hostName = "mainecoon";
  networking.networkmanager.enable = true;

  services.tailscale.enable = true;

  networking.nftables.enable = true;
  networking.firewall = {
    enable = true;
    trustedInterfaces = [ "tailscale0" ];
    allowedTCPPorts = [ ];
    allowedUDPPorts = [ ];
    checkReversePath = "loose";
  };

  systemd.services.tailscaled.serviceConfig.Environment = [
    "TS_DEBUG_FIREWALL_MODE=nftables"
  ];

  time.hardwareClockInLocalTime = true;

  # User
  users.users.arrow2nd = {
    isNormalUser = true;
    description = "arrow2nd";
    # ログアウト中も systemd --user のサービス（orca-serve 等）を維持する
    linger = true;
    extraGroups = [
      "wheel"
      "networkmanager"
      "video"
      "render"
      "kvm"
    ];
    shell = pkgs.zsh;
  };

  # Shell
  programs.zsh = {
    enable = true;
    # 補完ファイルの配布は維持し、初期化は Sheldon の compinit -i に任せる。
    enableGlobalCompInit = false;
  };

  # Secret Service (ヘッドレス環境での Orca サインイン保存用)
  services.gnome.gnome-keyring.enable = true;
  services.gnome.gcr-ssh-agent.enable = false;

  # llama-server
  systemd.tmpfiles.rules = [
    "d /home/arrow2nd/models 0755 arrow2nd users -"
  ];

  systemd.services.llama-server = lib.mkIf (!useStrata) {
    description = "llama.cpp router server (ROCm)";
    after = [ "network-online.target" "tailscaled.service" ];
    wants = [ "network-online.target" ];
    wantedBy = [ "multi-user.target" ];

    serviceConfig = {
      User = "arrow2nd";
      Group = "users";
      SupplementaryGroups = [ "video" "render" ];
      ExecStart = lib.escapeShellArgs [
        "${llamaCppRocm}/bin/llama-server"
        "--host" "127.0.0.1"
        "--port" "8080"
        "--models-dir" "/home/arrow2nd/models"
        "--models-preset" "${llamaModelsPreset}"
        "--models-max" "1"
        "--sleep-idle-seconds" "600"
        "-ngl" "99"
        "--fit" "on"
        "--flash-attn" "on"
        "--cache-type-k" "q8_0"
        "--cache-type-v" "q8_0"
      ];
      Restart = "on-failure";
      RestartSec = 5;
    };
  };

  # ホストのループバックからのみ転送し、推論プロセスのネットワーク名前空間を分離する。
  systemd.sockets.strata-proxy = lib.mkIf useStrata {
    wantedBy = [ "sockets.target" ];
    listenStreams = [ "127.0.0.1:8080" ];
  };

  systemd.services.strata-proxy = lib.mkIf useStrata {
    bindsTo = [ "strata.service" ];
    after = [ "strata.service" ];
    unitConfig.JoinsNamespaceOf = "strata.service";
    serviceConfig = {
      PrivateNetwork = true;
      DynamicUser = true;
      ProtectHome = true;
      ExecStart = "${pkgs.systemd}/lib/systemd/systemd-socket-proxyd 127.0.0.1:8081";
    };
  };

  systemd.services.strata = lib.mkIf useStrata {
    description = "Strata Qwen4 Compact (ROCm)";
    wantedBy = [ "multi-user.target" ];
    environment.HOME = "/tmp";
    serviceConfig = {
      ExecStart = import ./strata.nix { inherit pkgs; };
      ExecStartPost = "${pkgs.curl}/bin/curl -fsS --retry 60 --retry-connrefused --retry-delay 1 -o /dev/null http://127.0.0.1:8081/v1/models";
      DynamicUser = true;
      SupplementaryGroups = [ "render" ];
      DevicePolicy = "closed";
      DeviceAllow = [ "/dev/kfd rw" "/dev/dri/renderD128 rw" ];
      PrivateNetwork = true;
      PrivateTmp = true;
      ProtectHome = true;
      ProtectSystem = "strict";
      ProtectKernelTunables = true;
      ProtectKernelModules = true;
      ProtectControlGroups = true;
      RestrictNamespaces = true;
      NoNewPrivileges = true;
      Restart = "on-failure";
      RestartSec = 5;
    };
  };

  # Packages
  environment.systemPackages = with pkgs; import ../../modules/linux/base-packages.nix pkgs ++ [
    ghostty.terminfo # Ghostty からの SSH 接続用

    # AMD GPU / ROCm 確認・監視用
    rocmPackages.rocminfo
    rocmPackages.rocm-smi
    amdgpu_top
    btop-rocm
  ];

  # System Version
  system.stateVersion = "26.05";
}
