{ lib, pkgs, ... }:
{
  imports = [
    ./orca-access.nix
    ./oomd.nix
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
