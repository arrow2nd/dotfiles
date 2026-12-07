{ config, pkgs, ... }:

{
  imports = [
    ./hardware-configuration.nix
    ../../modules/nix-settings.nix
    ../../modules/linux/fonts.nix
    ../../modules/linux/fcitx5-skk.nix
    ../../modules/linux/docker.nix
    ../../modules/linux/clamav.nix
  ];

  # Use the systemd-boot EFI boot loader.
  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;
  boot.loader.systemd-boot.configurationLimit = 20;

  # Use latest kernel.
  boot.kernelPackages = pkgs.linuxPackages_latest;

  # Hardware
  # マイクロコード更新は hardware-configuration.nix 側でこれに連動して有効になる
  hardware.enableRedistributableFirmware = true;

  hardware.bluetooth = {
    enable = true;
    powerOnBoot = true;
  };

  # zram Swap
  zramSwap.enable = true;

  # Configure network connections interactively with nmcli or nmtui.
  networking.hostName = "devon";
  networking.hosts = {
    "127.0.0.1" = [
      "local.katasu.me"
      "local.yondako.com"
    ];
  };
  networking.networkmanager.enable = true;

  # Tailscale
  services.tailscale.enable = true;

  networking.nftables.enable = true;
  networking.firewall = {
    enable = true;
    trustedInterfaces = [ "tailscale0" ];
    allowedTCPPorts = [];
    allowedUDPPorts = [];
    checkReversePath = "loose";
  };

  systemd.services.tailscaled.serviceConfig.Environment = [
    "TS_DEBUG_FIREWALL_MODE=nftables"
  ];

  # Set your time zone.
  time.timeZone = "Asia/Tokyo";

  i18n.defaultLocale = "ja_JP.UTF-8";
  i18n.extraLocaleSettings = {
    LC_MESSAGES = "en_US.UTF-8";
  };

  console.keyMap = "us";

  # User
  users.users.arrow2nd = {
    isNormalUser = true;
    description = "arrow2nd";
    extraGroups = [
      "wheel"
      "networkmanager"
      "bluetooth"
      "video"
      "audio"
      "input"
      "render"
      "kvm"
      "dialout"
    ];
    shell = pkgs.zsh;
  };

  # Shell
  programs.zsh.enable = true;

  # ld-linux
  programs.nix-ld.enable = true;

  # 1Password
  programs._1password.enable = true;
  programs._1password-gui = {
    enable = true;
    polkitPolicyOwners = [ "arrow2nd" ];
  };

  services.onepassword-secrets = {
    enable = true;
    tokenFile = "/etc/opnix-token";
    secrets = {
      # NAS
      smbCreds = {
        reference = "op://nixos-devon/omv_smb2/credentials";
        mode = "0600";
      };

      takumiGuardToken = {
        reference = "op://nixos-devon/takumi_guard/token";
        mode = "0600";
        owner = "arrow2nd";
        group = "users";
      };
    };
  };

  # Wayland / niri
  programs.niri.enable = true;

  # niri-flake が起動する polkit agent を無効化（polkit-gnome つかう）
  systemd.user.services.niri-flake-polkit.enable = false;

  # xdg-desktop-portal
  xdg.portal = {
    enable = true;
    extraPortals = with pkgs; [
      xdg-desktop-portal-gtk
      xdg-desktop-portal-gnome
    ];
  };

  # polkit + 指紋認証
  security.polkit.enable = true;
  services.fprintd.enable = true;

  security.pam.services = {
    sudo.fprintAuth = true;
    # XXX: hyprlock は fprintd を直接使ってパスワードと並行して待つ。
    # PAM 側にも pam_fprintd を入れると指紋の待機中にパスワードを受け付けなくなる
    hyprlock.fprintAuth = false;
    polkit-1.fprintAuth = true;
    login.fprintAuth = true;
  };

  # SSH
  services.gnome.gcr-ssh-agent.enable = false;

  # AT-SPI
  services.gnome.at-spi2-core.enable = true;

  # Audio
  security.rtkit.enable = true;
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
    pulse.enable = true;
  };

  # Graphics
  hardware.graphics = {
    enable = true;
    enable32Bit = true;
  };

  # Steam
  programs.steam = {
    enable = true;
    # Windows 向けのゲームを Proton で動かすため
    protontricks.enable = true;
  };

  # ly (DM)
  services.displayManager.ly = {
    enable = true;
  };

  # Packages
  environment.systemPackages = with pkgs; [
    gcc
    git
    vim
    curl
    wget
    less
    unzip
    usbutils
    pciutils
    cifs-utils # SMB クライアント

    # polkit の action ファイルを system 側に置く必要がある
    gparted
  ];

  # nautilus
  services.gvfs.enable = true;
  services.udisks2.enable = true;

  # NAS マウント
  fileSystems."/mnt/nyas" = {
    device = "//100.113.168.37/nyas";
    fsType = "cifs";
    options = let
      automount_opts = "x-systemd.automount,noauto,x-systemd.idle-timeout=60,x-systemd.device-timeout=5s,x-systemd.mount-timeout=5s";
      smb-creds-path = config.services.onepassword-secrets.secretPaths.smbCreds;
    in [
      "${automount_opts},credentials=${smb-creds-path},uid=1000,gid=100,vers=2.0"
    ];
  };

  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 30d";
  };

  nix.optimise.automatic = true;

  # System Version
  system.stateVersion = "26.05";
}
