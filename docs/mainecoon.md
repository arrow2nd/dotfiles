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

その後、クライアント側（devon / Orca Mobile）または `mainecoon` 上の `orca-ide auth login` から Orca アカウントへサインインする。

> [!NOTE]
> パスワードレスのデフォルトキーリングは `~/.local/share/keyrings/Default_keyring.keyring`（`0600`）に平文でシークレットを保存する。ディスク上の暗号化を優先する場合はパスワード付き `login.keyring` を作成し、再起動のたびに `printf '%s' "$PASS" | gnome-keyring-daemon --unlock --components=secrets` 等でアンロックしてから `systemctl --user restart orca-serve` を実行する。

### Orca リモートサーバーのペアリング

`orca-serve`（ポート `6768`）は `systemd --user` で常駐する。初回のみ `mainecoon` 上でペアリングコードを発行して各端末を登録する。

devon などの PC 版 Orca 用:

```sh
orca-ide pair --address mainecoon
```

発行されたリンクを devon 側の Orca（`Settings → Remote Orca Servers → Add Server`）に貼るか、CLI で登録する:

```sh
orca-ide environment add --name mainecoon --pairing-code '<発行されたリンク>'
```

Orca Mobile 用（QR コードが表示される。MagicDNS の短名が引けない場合は `$(tailscale ip -4)` を指定）:

```sh
orca-ide pair --mobile --address mainecoon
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
