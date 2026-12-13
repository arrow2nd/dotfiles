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
