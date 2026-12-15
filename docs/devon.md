# devon

## セットアップ

UI フォントの x12y12pxMaruMinyaM は Booth 配布で再配布できないので、Booth
からダウンロードして `~/dotfiles/assets/` (gitignore 済み) に置き、先に Nix
store に追加しておく。

```sh
nix-store --add-fixed sha256 ~/dotfiles/assets/x12y12pxMaruMinyaM.ttf
```

追加したファイルはシステムの closure に含めているので GC で消えない。store
への追加は端末ごとに 1 回でよい。

```sh
sudo nixos-rebuild switch --flake ~/dotfiles/nix#devon
```

## Takumi Guard の設定同期

Home Manager の反映時に opnix からトークンを読み、次の項目を同期する。

- `~/.npmrc` の既定レジストリと npm.flatt.tech 用トークン
- `~/.config/pip/pip.conf` の `[global]` の `index-url`
- `~/.netrc` の `golang.flatt.tech` のログイン名とパスワード

トークンを取得できない場合は既存の設定を維持する。npm と pip のファイルが存在しない場合のみ、認証情報を含まない既定値で作成する。
トークンの失効や削除に伴う既存の認証情報の消去は別途行う。
同期先は本人所有の通常ファイルとし、シンボリックリンクや複数のハードリンクがある場合は同期を中止する。
