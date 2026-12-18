{ config, lib, pkgs, ... }:
{
  imports = [ ../nix-settings.nix ];

  # home-manager 側の SSH agent とコミット署名も osConfig 経由でこの値に従う
  options.onePassword.enable = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = "1Password を入れ、SSH agent とコミット署名に使うか";
  };

  config = {
    nixpkgs.hostPlatform = "aarch64-darwin";

    # 実行日時は nix-darwin のデフォルト（毎週日曜 3:15）
    nix.gc = {
      automatic = true;
      options = "--delete-older-than 30d";
    };

    nix.optimise.automatic = true;

    programs.zsh.enable = true;

    fonts.packages = with pkgs; [
      plemoljp-nf
      udev-gothic-nf
    ];

    # GUI アプリと nix に移さない CLI は Homebrew のまま
    # ホスト固有のものは各ホストの configuration.nix に足す（list なので結合される）
    homebrew = {
      enable = true;
      onActivation = {
        autoUpdate = false;
        cleanup = "none";
      };

      casks =
        [
          "firefox"
          "google-chrome"
          "shottr"
          "visual-studio-code"
        ]
        ++ lib.optionals config.onePassword.enable [
          "1password"
          "1password-cli"
        ];
    };

    system.stateVersion = 7;
  };
}
