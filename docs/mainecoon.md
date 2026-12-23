# mainecoon

どっしり構えてるやつ

## セットアップ

```sh
sudo nixos-rebuild switch --flake ~/dotfiles/nix#mainecoon
```

適用後、Tailscale にログインする

```sh
sudo tailscale up
```

`mise` 管理のランタイム導入と GitHub 認証を行う

```sh
mise install
gh auth login
```

### Orca リモートサーバーのキーリング初期化とサインイン

`mainecoon` はヘッドレス環境のため、`gnome-keyring-daemon`（`secrets` コンポーネントのみ）を `systemd --user` で常駐させ、`orca-serve` には `ORCA_ELECTRON_ARGS=--password-store=gnome-libsecret` を渡している。

初回のみ、`mainecoon` 上でデフォルトキーリングを作成する（再起動後も無人アンロックできるようパスワードレス形式を使う。暗号化キーリングを使いたい場合は後述の通り手動アンロック運用となる）:

```sh
mkdir -p ~/.local/share/keyrings
chmod 700 ~/.local/share/keyrings
cat > ~/.local/share/keyrings/Default_keyring.keyring <<'EOF'
[keyring]
display-name=Default keyring
ctime=0
mtime=0
lock-on-idle=false
lock-after=false
EOF
printf 'Default_keyring' > ~/.local/share/keyrings/default
chmod 600 ~/.local/share/keyrings/Default_keyring.keyring ~/.local/share/keyrings/default
```

キーリング作成後、`gnome-keyring` と `orca-serve` を再起動してアンロック状態を確認する:

```sh
systemctl --user restart gnome-keyring orca-serve
gdbus call --session --dest org.freedesktop.secrets \
  --object-path /org/freedesktop/secrets/aliases/default \
  --method org.freedesktop.DBus.Properties.Get org.freedesktop.Secret.Collection Locked
# (<false>,) が返ればアンロック済み
```

その後、devon の Orca または `mainecoon` 上の `orca-ide auth login` から Orca アカウントへサインインする。

> [!NOTE]
> パスワードレスのデフォルトキーリングは `~/.local/share/keyrings/Default_keyring.keyring`（`0600`）に平文でシークレットを保存する。ディスク上の暗号化を優先する場合はパスワード付き `login.keyring` を作成し、再起動のたびに `printf '%s' "$PASS" | gnome-keyring-daemon --unlock --components=secrets` 等でアンロックしてから `systemctl --user restart orca-serve` を実行する。

### Colab CLI

`colab` コマンド（google-colab-cli 0.8.1）を Nix で導入している。パッケージ定義は `nix/pkgs/google-colab-cli.nix` にあり、nixpkgs の版が依存制約を満たさない `filelock` と `typer`、および nixpkgs に無い `jupyter-kernel-client` と `jupyter-mimetypes` を同ファイル内で定義している。

初回の OAuth2 認証では、`colab` の出力する URL を手元の端末のブラウザで開いて認可する。取得したトークンは OS のキーリングに保存されるため、先に上記のキーリング初期化を済ませておく。ヘッドレス環境でキーリングを使わない場合は `--auth=adc` で Application Default Credentials を使う。

### Orca と接続制限

Orca の TCP 6768 は本体と Tailscale 経由の端末から接続できる。Tailscale ACL で `tag:client` からの接続を許可し、Orca のペアリング認証でクライアントを認証する。LAN からの接続と応答は `orca_access` テーブルで遮断する。

```sh
sudo nft list table inet orca_access
```

### Orca リモートサーバーのペアリング

`orca-serve` は異常終了時に 10 秒から 5 段階で最大 300 秒まで再試行間隔を延ばす。手動停止時は自動再起動しない。初回のみ `mainecoon` 上で devon 用のペアリングコードを発行する。

```sh
orca-ide pair --address mainecoon
```

発行されたリンクを devon 側の Orca（`Settings → Remote Orca Servers → Add Server`）に貼るか、CLI で登録する:

```sh
orca-ide environment add --name mainecoon --pairing-code '<発行されたリンク>'
```

## 更新

```sh
git -C ~/dotfiles pull
sudo nixos-rebuild switch --flake ~/dotfiles/nix#mainecoon
```

## 動作確認

GPU / ROCm の認識確認:

```sh
rocminfo | grep -E "Name:|Marketing Name:"
rocm-smi
amdgpu_top
```

Orca リモートサーバーの稼働確認:

```sh
systemctl --user status orca-serve
orca-ide serve service status
```
