# dotfiles

<img width="1920" height="1200" alt="image" src="https://github.com/user-attachments/assets/673b0ec0-154e-467f-913b-a46063a1209b" />

## 環境

- NixOS or macOS (Apple Silicon)
- Nix (flakes)

### フォント

[PlemolJP (Nerd Fonts)](https://github.com/yuru7/PlemolJP)

NixOS (devon) では UI フォントに x12y12pxMaruMinyaM を使う。Booth 配布で再配布できないので、リポジトリには含めていない。
Booth からダウンロードして `~/dotfiles/assets/` (gitignore 済み) に置き、初回の switch の前に Nix store へ追加しておくこと。

```sh
nix-store --add-fixed sha256 ~/dotfiles/assets/x12y12pxMaruMinyaM.ttf
```

追加したファイルはシステムの closure に含めているので GC で消えない。store への追加は端末ごとに 1 回でよい。

## 手順

```sh
git clone https://github.com/arrow2nd/dotfiles.git $HOME/dotfiles
```

## 追記

- `mise` 管理のランタイム（`.config/mise/config.toml`）は自動で入らないので、初回セットアップ後に `mise install` を実行すること

## 構成の検証

PR、main への push、手動実行で GitHub Actions の `Check dotfiles` が Python テストと全ホストの構成評価を行う。週次の lock 更新では、更新先の PR がある場合に同じ検証を更新ワークフローからも呼び出す。評価では実機への反映やパッケージのビルドは行わない。

リポジトリのルートで次のコマンドを実行すると、同じ検証をローカルで行える。

```sh
nix shell --inputs-from ./nix nixpkgs#python3 nixpkgs#shfmt nixpkgs#trash-cli \
  --command python3 -B -m unittest discover -s tests -v
for output in nixosConfigurations darwinConfigurations; do
  nix eval --no-update-lock-file --json "./nix#$output" \
    --apply 'builtins.mapAttrs (_: host: host.config.system.build.toplevel.drvPath)' || break
done
```

## Home Manager の退避ファイル

リンク作成時に退避する既存ファイルには、同じディレクトリで `.hm-backup.<UTC日時>.<プロセス番号>` を付ける。
従来の `.hm-backup` も含めて自動削除しない。復元時は内容を確認し、管理対象のリンク先に直接書き込まないこと。
