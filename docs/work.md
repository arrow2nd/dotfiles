# work

仕事の

## セットアップ

[nix-installer](https://github.com/NixOS/nix-installer) で Nix を入れる

```sh
curl -sSfL https://artifacts.nixos.org/nix-installer | sh -s -- install --enable-flakes
```

初回は darwin-rebuild がまだ無いので↓で

```sh
sudo nix run --extra-experimental-features 'nix-command flakes' nix-darwin/nix-darwin-26.05#darwin-rebuild -- switch --flake ~/dotfiles/nix#work
```

2回目以降はこう

```sh
sudo darwin-rebuild switch --flake ~/dotfiles/nix#work
```

## Git のメアド

仕事用のメアドはリポジトリに置きたくないので nix には入れてない
`~/.config/git/config.local` に書くこと

```ini
[user]
	email = <仕事のメアド>
```

## GitHub

SSH は使わず、GitHub には HTTPS で接続する。gh を git の認証ヘルパーとして Nix で登録しているので、初回に gh でログインする（接続方式は HTTPS を選ぶ）。

```sh
gh auth login
```

コミット署名は行わない。

## IME (rinze)

初回の switch の後、システム設定の「キーボード」→「入力ソース」→「編集」→「＋」から「日本語」配下の `rinze` を追加する。
一覧に出ない場合は再ログインする。
