{ ... }:
let
  # 初回構築用に flake.nix で宣言するキャッシュを構築後も利用する。
  inherit (import ../flake.nix) nixConfig;
in
{
  nix.settings = {
    experimental-features = [ "nix-command" "flakes" ];
    # cache.nixos.org は NixOS / nix-darwin がデフォルトで足すのでここには書かない
    substituters = [
      "https://nix-community.cachix.org"
      "https://niri.cachix.org"
    ] ++ nixConfig.extra-substituters;
    trusted-public-keys = [
      "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
      "niri.cachix.org-1:Wv0OmO7PsuocRKzfDoJ3mulSl7Z6oezYhGhR+3W2964="
    ] ++ nixConfig.extra-trusted-public-keys;
  };

  nixpkgs.config.allowUnfree = true;
}
