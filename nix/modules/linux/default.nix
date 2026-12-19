{ ... }:
{
  imports = [
    ../nix-settings.nix
    ./docker.nix
  ];

  zramSwap.enable = true;

  time.timeZone = "Asia/Tokyo";
  i18n.defaultLocale = "ja_JP.UTF-8";
  i18n.extraLocaleSettings.LC_MESSAGES = "en_US.UTF-8";
  console.keyMap = "us";

  programs.nix-ld.enable = true;

  # Android / ADB 端末用。一般の Android 端末は systemd の uaccess ルールに任せ、
  # Echo Show などの Amazon 端末 (VID 1949) は MODE 0666 で明示的に許可する。
  services.udev.extraRules = ''
    SUBSYSTEM=="usb", ATTR{idVendor}=="1949", MODE="0666"
  '';

  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 30d";
  };

  nix.optimise.automatic = true;
}
