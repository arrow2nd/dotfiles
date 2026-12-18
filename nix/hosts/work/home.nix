{ lib, pkgs, ... }:
let
  skkDictionaries = import ../../pkgs/skk-dictionaries.nix { inherit pkgs; };

  macskkDictionaries = pkgs.linkFarm "macskk-dictionaries" {
    "SKK-JISYO.L" = "${pkgs.skkDictionaries.l}/share/skk/SKK-JISYO.L";
    "SKK-JISYO.imas.utf8" = skkDictionaries.imas;
    "SKK-JISYO.emoji.utf8" = skkDictionaries.emoji;
  };
in
{
  imports = [
    ../../home/common
    ../../home/darwin
  ];

  programs.ssh.enable = lib.mkForce false;

  llmAgents.enableNonClaude = false;

  rinze.enable = false;

  home.activation.macskkDictionaries = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    macskkContainer="$HOME/Library/Containers/net.mtgto.inputmethod.macSKK"
    if [ -d "$macskkContainer" ]; then
      macskkDictDir="$macskkContainer/Data/Documents/Dictionaries"
      run mkdir -p "$macskkDictDir"
      for src in ${macskkDictionaries}/*; do
        dst="$macskkDictDir/$(basename "$src")"
        if ! cmp -s "$src" "$dst"; then
          run install -m 644 "$src" "$dst" || warnEcho "macSKK の辞書を配置できなかった: $dst"
        fi
      done
    else
      warnEcho "macSKK のコンテナが無いので辞書の配置を飛ばした。macSKK を一度有効にしてから再度 switch する"
    fi
  '';
}
