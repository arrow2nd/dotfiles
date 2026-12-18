{ pkgs, inputs, ... }:

let
  # TODO: nixpkgs 26.05 に safe-chain が入るまで unstable から取る
  safe-chain = inputs.nixpkgs-unstable.legacyPackages.${pkgs.stdenv.hostPlatform.system}.safe-chain;

  # `safe-chain setup-ci` と同じ shim を生成する。
  # 対象のパッケージマネージャーは同梱の aikido-* コマンドから導き、upstream の対応追加に追従させる。
  # setup-ci は ~/.safe-chain に書き込むため使わず、ビルド時にテンプレートを展開する。
  shims = pkgs.runCommand "safe-chain-shims" { } ''
    template=$(find ${safe-chain}/lib -path '*/path-wrappers/templates/unix-wrapper.template.sh' | head -n 1)
    if [ -z "$template" ]; then
      echo "safe-chain の shim テンプレートが見つかりません" >&2
      exit 1
    fi
    mkdir -p $out
    for cmd in ${safe-chain}/bin/aikido-*; do
      aikido=$(basename "$cmd")
      tool=''${aikido#aikido-}
      sed -e "s|{{PACKAGE_MANAGER}}|$tool|g" -e "s|{{AIKIDO_COMMAND}}|$aikido|g" "$template" > "$out/$tool"
      chmod 755 "$out/$tool"
    done
  '';
in
{
  home.packages = [ safe-chain ];

  # PATH への追加は .zshenv で行う。mise の shims より前に置く必要があるため
  xdg.dataFile."safe-chain/shims".source = shims;
}
