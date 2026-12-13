{ pkgs, inputs, ... }:
{
  i18n.inputMethod = {
    enable = true;
    type = "fcitx5";
    fcitx5.addons = with pkgs; [
      inputs.rinze.packages.${pkgs.stdenv.hostPlatform.system}.fcitx5-rinze
      qt6Packages.fcitx5-configtool
    ];
    fcitx5.waylandFrontend = true;
  };
}
