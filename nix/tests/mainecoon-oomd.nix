{ pkgs }:
pkgs.testers.nixosTest {
  name = "mainecoon-oomd";
  globalTimeout = 180;

  nodes.machine =
    { pkgs, ... }:
    {
      imports = [ ../hosts/mainecoon/oomd.nix ];

      virtualisation.memorySize = 1536;
      virtualisation.cores = 2;

      users.users.test = {
        isNormalUser = true;
        uid = 1000;
        linger = true;
      };

      environment.systemPackages = [
        pkgs.python3
        pkgs.attr
        pkgs.coreutils
      ];

      # 本番と同じ zram swap 構成にする。
      zramSwap.enable = true;
      zramSwap.memoryPercent = 50;

      # user.slice の外にいる守る対象の代表として実物の tailscaled を動かす。
      services.tailscale.enable = true;

      # 圧力を意図的に出し続ける作業。MemoryHigh で VM 全体の OOM を避けつつ
      # oomd が監視する slice の full pressure を上げる。
      environment.etc."hog-throttled.py".text = ''
        import time
        chunks = []
        while True:
            chunks.append(bytearray(8 * 1024 * 1024))
            for b in chunks[-4:]:
                for i in range(0, len(b), 4096):
                    b[i] = (b[i] + 1) % 256
            time.sleep(0.02)
      '';

      environment.etc."light.py".text = ''
        import time
        data = bytearray(20 * 1024 * 1024)
        while True:
            data[0] = (data[0] + 1) % 256
            time.sleep(0.2)
      '';
    };

  testScript = ''
    import shlex, time

    machine.wait_for_unit("multi-user.target")
    machine.wait_for_unit("systemd-oomd.service")
    machine.wait_for_unit("user@1000.service")
    machine.wait_for_unit("tailscaled.service")

    userenv = "runuser -u test -- env XDG_RUNTIME_DIR=/run/user/1000 DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus"
    sleep = "/run/current-system/sw/bin/sleep"
    python = "/run/current-system/sw/bin/python3"

    def user_cmd(cmd):
        return f"{userenv} {cmd}"

    def launch(unit, slice, argv, extra=""):
        run = user_cmd(
            f"systemd-run --user --scope --quiet --unit={shlex.quote(unit)} "
            f"--slice={slice} {extra} {argv}"
        )
        log = f"/tmp/launch-{unit.replace(chr(92), '_')}.log"
        machine.succeed(f"setsid {run} >{shlex.quote(log)} 2>&1 </dev/null &")

    def unit_prop(unit, prop):
        return machine.succeed(
            user_cmd(f"systemctl --user show {shlex.quote(unit)} -p {prop} --value")
        ).strip()

    def assert_active(unit):
        state = machine.succeed(
            user_cmd(f"systemctl --user is-active {shlex.quote(unit)}")
        ).strip()
        assert state == "active", f"{unit}: {state}"

    print("=== oomd config ===")
    oomd_conf = machine.succeed("cat /etc/systemd/oomd.conf")
    slice_conf = machine.succeed("cat /etc/systemd/user/slice.d/overrides.conf")
    print(oomd_conf)
    print(slice_conf)
    assert "DefaultMemoryPressureDurationSec=10s" in oomd_conf
    assert "ManagedOOMMemoryPressure=kill" in slice_conf
    assert "ManagedOOMMemoryPressureLimit=50%" in slice_conf
    assert "ManagedOOMMemoryPressureDurationSec=" not in slice_conf
    print(machine.succeed("oomctl"))

    # orca-serve.service は本番では home-manager が ~/.config に置くため、それと同じ場所に作る。
    machine.succeed("runuser -u test -- mkdir -p /home/test/.config/systemd/user")
    machine.succeed("""cat > /home/test/.config/systemd/user/orca-serve.service <<'EOF'
    [Service]
    ExecStart=/run/current-system/sw/bin/sleep 100000
    EOF
    chown -R test:users /home/test/.config/systemd/user
    """)
    machine.succeed(user_cmd("systemctl --user daemon-reload"))
    machine.succeed(user_cmd("systemctl --user start orca-serve.service"))

    protected_units = [
        "orca-serve.service",
        "orca-daemon-44cfcff9-710d-4be2-9e94-8ae773b493aa.scope",
        "orca-terminal-host-d8ea99aa-fdd6-4eb8-90fd-8e43b31c4877.scope",
        r"app-orca\x2dide-1441.scope",
    ]
    launch("orca-daemon-44cfcff9-710d-4be2-9e94-8ae773b493aa", "app.slice", sleep + " 10000")
    launch("orca-terminal-host-d8ea99aa-fdd6-4eb8-90fd-8e43b31c4877", "app.slice", sleep + " 10000")
    launch(r"app-orca\x2dide-1441", "app.slice", sleep + " 10000")
    launch("ordinary-work", "app.slice", python + " /etc/light.py")
    machine.sleep(2)

    print("=== protected units ===")
    for unit in protected_units:
        assert_active(unit)
        pref = unit_prop(unit, "ManagedOOMPreference")
        print(f"{unit}: ManagedOOMPreference={pref}")
        assert pref == "omit", f"{unit}: {pref}"
    print("ordinary-work.scope:", unit_prop("ordinary-work.scope", "ManagedOOMPreference"))
    assert unit_prop("ordinary-work.scope", "ManagedOOMPreference") == "none"

    xattrs = machine.succeed(
        "getfattr -R -d -m 'user.oomd.*' /sys/fs/cgroup/user.slice/user-1000.slice/user@1000.service 2>&1 || true"
    )
    print(xattrs)
    assert xattrs.count('user.oomd_omit="1"') == len(protected_units)

    # Orca の agent 相当の scope でメモリ圧力を出す。
    hog_unit = "orca_provider_orca_daemon_44cfcff9_710d_4be2_9e94_8ae773b493aa_1606_1221"
    hog_slice = "orca_ptys_orca_daemon_44cfcff9_710d_4be2_9e94_8ae773b493aa.slice"
    print("=== starting provider hog ===")
    t0 = time.monotonic()
    launch(hog_unit, hog_slice, python + " /etc/hog-throttled.py", "--property=MemoryHigh=128M")

    state = "unknown"
    while time.monotonic() - t0 < 60:
        machine.sleep(1)
        state = unit_prop(hog_unit + ".scope", "ActiveState")
        if state not in ("active", "activating"):
            break
    elapsed = time.monotonic() - t0
    print(f"provider scope state={state} after {elapsed:.1f}s")
    assert state not in ("active", "activating"), "provider hog was not stopped"
    assert elapsed < 60
    assert unit_prop(hog_unit + ".scope", "Result") == "oom-kill"

    oomd_journal = machine.succeed("journalctl -u systemd-oomd --no-pager")
    print(oomd_journal)
    assert (
        f"Marked /user.slice/user-1000.slice/user@1000.service/{hog_slice}/{hog_unit}.scope "
        "for killing due to memory pressure"
    ) in oomd_journal
    assert " being " in oomd_journal and "> 50.00% for > 10s with reclaim activity" in oomd_journal

    print("=== survivors ===")
    for unit in protected_units + ["ordinary-work.scope"]:
        assert_active(unit)
        print(f"{unit}: active")
    assert machine.succeed("systemctl is-active tailscaled.service").strip() == "active"
    assert machine.succeed("systemctl is-active user@1000.service").strip() == "active"
    print("tailscaled.service / user@1000.service: active")

    print("=== omit check ===")
    # 隣の普通の作業を止め、omit を付けた保護対象 scope 自身に圧力を出させる。
    machine.succeed(user_cmd("systemctl --user stop ordinary-work.scope || true"))
    machine.sleep(1)
    protected_hog = "orca-daemon-11111111-2222-3333-4444-555555555555"
    launch(protected_hog, "app.slice", python + " /etc/hog-throttled.py", "--property=MemoryHigh=64M")
    t0 = time.monotonic()
    machine.sleep(3)
    assert_active(protected_hog + ".scope")
    assert unit_prop(protected_hog + ".scope", "ManagedOOMPreference") == "omit"
    pressure_file = (
        "/sys/fs/cgroup/user.slice/user-1000.slice/user@1000.service/app.slice/memory.pressure"
    )
    over_since = None
    max_avg10 = 0.0
    while time.monotonic() - t0 < 120:
        p = machine.succeed(f"cat {pressure_file}")
        full_line = [l for l in p.splitlines() if l.startswith("full")][0]
        avg10 = float(full_line.split()[1].split("=")[1])
        max_avg10 = max(max_avg10, avg10)
        now = time.monotonic()
        if avg10 > 50:
            if over_since is None:
                over_since = now
            elif now - over_since >= 12:
                break
        else:
            over_since = None
        machine.sleep(1)
    else:
        raise AssertionError("app.slice pressure did not stay above 50% for 12s")

    print(f"app.slice max full avg10={max_avg10:.2f}%")
    assert_active(protected_hog + ".scope")
    oomd_journal_after = machine.succeed("journalctl -u systemd-oomd --no-pager")
    assert protected_hog not in oomd_journal_after, "oomd killed omitted protected scope"
    print("omitted protected scope survived pressure above 50% for > 10s")
    machine.succeed(user_cmd(f"systemctl --user stop {protected_hog}.scope || true"))
  '';
}
