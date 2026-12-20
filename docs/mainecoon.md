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

### Orca と推論 API の接続制限

Orca の TCP 6768 は本体と Tailscale 経由の端末から接続できる。Tailscale ACL で `tag:client` からの接続を許可し、Orca のペアリング認証でクライアントを認証する。LAN からの接続と応答は `orca_access` テーブルで遮断する。

推論 API は本体の `127.0.0.1:8080` のみで待ち受け、devon を含む他の端末には公開しない。Pi は mainecoon 上で実行し、`http://127.0.0.1:8080/v1` を使用する。

```sh
sudo nft list table inet orca_access
ss -lnt 'sport = :8080'
curl -fsS http://127.0.0.1:8080/v1/models
```

### Strata と llama.cpp の切り替え

`nix/hosts/mainecoon/inference.nix` の `useStrata` が mainecoon のサーバーと Pi のモデル一覧を切り替える。

- `true` では Strata v0.2.31 の Python サーバーと HIP 版 strata-q4-lite 0.1.79 で Qwen4 Compact を使用する。モデル本体と PLE の合計は約 23 GB で、初回ビルド時に Nix store へ取得する。入力はテキストのみ、コンテキストは 32,768 トークン。初回リクエスト時にモデルをロードし、無操作が 600 秒続くと解放する。
- `false` では llama.cpp と従来のモデル一覧を使用する。切り替え時に既存の GGUF や LoRA は削除しない。

Strata は専用のネットワーク名前空間で `127.0.0.1:8081` を待ち受ける。ホストの `127.0.0.1:8080` から systemd のソケットプロキシで転送する。ホームへのアクセスは遮断し、推論時の外部通信、画像入力、MCP は使用しない。llama.cpp 使用時もホストの `127.0.0.1:8080` のみで待ち受ける。

mainecoon で構成を反映する。推論中のリクエストは切り替え時に中断される。

```sh
sudo nixos-rebuild switch --flake ~/dotfiles/nix#mainecoon
curl -fsS http://127.0.0.1:8080/v1/models
pi --provider mainecoon --model qwen4-35b-a3b-compact
```

Strata 使用時は Pi で `mainecoon/qwen4-35b-a3b-compact` を選択する。llama.cpp に戻す場合は `useStrata = false;` に変更し、mainecoon の構成を再度反映する。devon の Pi にあったリモートモデル定義の削除は、devon 側の構成反映時に適用される。旧世代へのロールバックでは接続制限も旧設定に戻るため、対象世代を確認する。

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
