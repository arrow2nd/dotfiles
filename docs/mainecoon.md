# mainecoon

どっしり構えてるやつ

## セットアップ

```sh
sudo nixos-rebuild switch --flake ~/dotfiles/nix#mainecoon
```

適用後、Tailscale にログインする

```sh
sudo tailscale up
sudo systemctl restart devon-access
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

### Orca と llama.cpp の接続制限

TCP 6768 と 8080 は本体と Tailscale 経由の devon に限定する。Orca Mobile など他の端末からの既存接続も通信できなくなる。適用前に別途 SSH 接続を確保する。devon の Pi は引き続き `http://mainecoon:8080/v1` を使用する。

適用前に devon 本体で次の値を求め、`nix/hosts/mainecoon/devon-peer.py` の `DEVON_ID_HASH` と照合する。端末の再登録で ID が変わった場合は、この値を更新して再ビルドする。

```sh
tailscale status --json | jq -jer '.Self.ID' | sha256sum
```

`devon-access` は起動時、tailscaled の再起動時、nftables の再読み込み時にネットワークマップから許可先を取得する。照合できない場合は外部接続を許可しない。常時監視は行わないため、ログイン後やアドレス変更時、取得失敗からの復旧時は `sudo systemctl restart devon-access` で再取得する。アドレスを別端末に再割り当てする前に許可先をクリアするには `sudo systemctl stop devon-access` を実行する。

```sh
sudo nft list table inet devon_access
journalctl -u devon-access -b
```

`devon4` と `devon6` の内容を devon の `tailscale ip` と照合する。アドレスは公開しない。IPv6 の許可はサービス自体の IPv4 待受を変更しない。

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
