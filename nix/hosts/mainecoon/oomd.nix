{ lib, ... }:
{
  # Orca のエージェントが user scope でメモリを使い過ぎてマシン全体が固まるのを、
  # 既存の systemd-oomd に user-manager 配下の slice の圧力と swap 使用量を
  # 監視させて止める。
  systemd.oomd = {
    enable = true;
    enableUserSlices = true;
    settings.OOM = {
      # oomd.conf(5) の既定は 30s。固まる前に止めるため待ち時間を 10s に縮める。
      DefaultMemoryPressureDurationSec = "10s";
      # 今日の停止では swap が 15980MB / 16008MB (99.8%) まで達していた。
      # 既定の 90% では残りが少なすぎるため 60% (約 6.2GB の余裕) に下げる。
      # memory available が 40% 未満のときだけ発動し、確認間隔は 0.15s で待ち時間はない。
      SwapUsedLimit = "60%";
    };
  };

  # enableUserSlices が作る user slice 用 drop-in は 80% 固定で反応が遅い。
  # systemd-oomd.service(8) は user@$UID.service に 40% 程度を勧めているため、
  # 40% に下げる (待ち時間は oomd.conf の 10s を使う)。
  # 今日の停止時の平均 full pressure は user@1000.service で 35% 程度と 40% を
  # 下回っており、圧力だけでは発動しない恐れがあるため、swap の使い切りを
  # 合図にする ManagedOOMSwap=kill も同じ slice に加える。
  systemd.user.units."slice".text = lib.mkForce ''
    [Slice]
    ManagedOOMSwap=kill
    ManagedOOMMemoryPressure=kill
    ManagedOOMMemoryPressureLimit=40%
  '';

  # システム側の user.slice は root 所有なので、UID 1000 の scope に付けた
  # ManagedOOMPreference=omit が無視される (systemd.resource-control(5))。
  # 実際に user-manager 配下の slice (-.slice, app.slice, orca_ptys_*.slice など) だけを監視する。
  # tailscaled は system.slice にありこの監視対象外なので触られない。
  systemd.slices.user.sliceConfig = lib.mkForce { };

  # Orca の本体・daemon・端末ホストを oomd の kill 対象から外す。
  # systemd の prefix drop-in なので transient scope のインスタンス名にも効く。
  # 圧力経路では同じ所有者の slice 配下なので ManagedOOMPreference=omit が効く。
  # 一方 swap 経路は祖先を root (/) として所有者を比較するため
  # (systemd v260 oomd-util.c oomd_fetch_cgroup_oom_preference(..., NULL))、
  # UID 1000 所有の scope の omit は無視される (systemd.resource-control(5))。
  # そのため swap 使用量を 0 にして候補にならないよう MemorySwapMax=0 も付ける。
  systemd.user.units = {
    "orca-daemon-.scope" = {
      overrideStrategy = "asDropin";
      text = ''
        [Scope]
        ManagedOOMPreference=omit
        MemorySwapMax=0
      '';
    };
    "orca-terminal-host-.scope" = {
      overrideStrategy = "asDropin";
      text = ''
        [Scope]
        ManagedOOMPreference=omit
        MemorySwapMax=0
      '';
    };
    "app-orca\\x2dide-.scope" = {
      overrideStrategy = "asDropin";
      text = ''
        [Scope]
        ManagedOOMPreference=omit
        MemorySwapMax=0
      '';
    };
    "orca-serve.service" = {
      overrideStrategy = "asDropin";
      text = ''
        [Service]
        ManagedOOMPreference=omit
        MemorySwapMax=0
      '';
    };
  };
}
