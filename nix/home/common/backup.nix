{ lib, ... }:
{
  # 衝突検査とリンク作成で同じ退避先を使い、過去のバックアップを保持する。
  home.activation.backupSuffix = lib.hm.dag.entryBefore [ "checkLinkTargets" ] ''
    backupStamp=$(date -u +%Y%m%dT%H%M%SZ)
    export HOME_MANAGER_BACKUP_EXT="hm-backup.$backupStamp.$$"
  '';
}
