{ lib, ... }:
{
  # Orca のエージェントが user scope でメモリを使い過ぎてマシン全体が固まるのを、
  # 既存の systemd-oomd に user-manager 配下の slice を監視させて止める。
  systemd.oomd = {
    enable = true;
    enableUserSlices = true;
    # oomd.conf(5) の既定は 30s。固まる前に止めるため待ち時間を 10s に縮める。
    settings.OOM.DefaultMemoryPressureDurationSec = "10s";
  };

  # enableUserSlices が作る user slice 用 drop-in は 80% 固定で反応が遅い。
  # systemd-oomd.service(8) は user@$UID.service に 40% 程度を勧めているため、
  # 50% に下げる (待ち時間は oomd.conf の 10s を使う)。
  systemd.user.units."slice".text = lib.mkForce ''
    [Slice]
    ManagedOOMMemoryPressure=kill
    ManagedOOMMemoryPressureLimit=50%
  '';

  # システム側の user.slice は root 所有なので、UID 1000 の scope に付けた
  # ManagedOOMPreference=omit が無視される (systemd.resource-control(5))。
  # 実際に user-manager 配下の slice (-.slice, app.slice, orca_ptys_*.slice など) だけを監視する。
  # tailscaled は system.slice にありこの監視対象外なので触られない。
  systemd.slices.user.sliceConfig = lib.mkForce { };

  # Orca の本体・daemon・端末ホストを oomd の kill 対象から外す。
  # systemd の prefix drop-in なので transient scope のインスタンス名にも効く。
  systemd.user.units = {
    "orca-daemon-.scope" = {
      overrideStrategy = "asDropin";
      text = ''
        [Scope]
        ManagedOOMPreference=omit
      '';
    };
    "orca-terminal-host-.scope" = {
      overrideStrategy = "asDropin";
      text = ''
        [Scope]
        ManagedOOMPreference=omit
      '';
    };
    "app-orca\\x2dide-.scope" = {
      overrideStrategy = "asDropin";
      text = ''
        [Scope]
        ManagedOOMPreference=omit
      '';
    };
    "orca-serve.service" = {
      overrideStrategy = "asDropin";
      text = ''
        [Service]
        ManagedOOMPreference=omit
      '';
    };
  };
}
