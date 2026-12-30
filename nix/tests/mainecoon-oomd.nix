{ pkgs }:
pkgs.testers.nixosTest {
  name = "mainecoon-oomd";
  globalTimeout = 240;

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

      # MemoryHigh で圧力を出し続ける hog。固定サイズにして swap は 60% 未満に抑え、
      # 圧力経路だけを試す。
      environment.etc."pressure-hog.py".text = ''
        import sys, time
        mb = int(sys.argv[1])
        chunks = []
        for _ in range(mb // 8):
            b = bytearray(8 * 1024 * 1024)
            for i in range(0, len(b), 4096):
                b[i] = 1
            chunks.append(b)
        while True:
            for b in chunks:
                for i in range(0, len(b), 4096):
                    b[i] = (b[i] + 1) % 256
            time.sleep(0.05)
      '';

      # 隣の普通の作業。MemoryHigh=32M で 160MB 確保し、少しメモリと swap を使った状態で待機する。
      environment.etc."ordinary.py".text = ''
        import time
        data = bytearray(160 * 1024 * 1024)
        for i in range(0, len(data), 4096):
            data[i] = 1
        while True:
            time.sleep(1)
      '';

      # MemoryHigh=16M で指定 MB を確保し、swap 使用量を作るスコープ用。
      environment.etc."swap-hold.py".text = ''
        import sys, time
        mb = int(sys.argv[1])
        chunks = []
        for _ in range(mb // 8):
            b = bytearray(8 * 1024 * 1024)
            for i in range(0, len(b), 4096):
                b[i] = 1
            chunks.append(b)
        while True:
            for b in chunks:
                b[0] = (b[0] + 1) % 256
            time.sleep(0.2)
      '';

      # MemorySwapMax=0 で RAM を占有し、MemAvailable を下げるためのスコープ用。
      environment.etc."ram-hold.py".text = ''
        import sys, time
        mb = int(sys.argv[1])
        chunks = []
        for _ in range(mb // 8):
            b = bytearray(8 * 1024 * 1024)
            for i in range(0, len(b), 4096):
                b[i] = 1
            chunks.append(b)
        while True:
            time.sleep(1)
      '';

      # MemoryHigh を付けず、メモリと swap を使い切っていく hog。
      environment.etc."main-hog.py".text = ''
        import os, time
        block = os.urandom(1024 * 1024) * 32
        chunks = []
        target = 1250 * 1024 * 1024
        size = 0
        while size < target:
            b = bytearray(block)
            chunks.append(b)
            size += len(b)
            time.sleep(0.08)
        while True:
            for b in chunks:
                for i in range(0, len(b), 4096):
                    b[i] ^= 1
      '';
    };

  testScript = ''
    import shlex, time

    machine.wait_for_unit("multi-user.target")
    machine.wait_for_unit("systemd-oomd.service")
    machine.wait_for_unit("user@1000.service")
    machine.wait_for_unit("tailscaled.service")

    userenv = "runuser -u test -- env XDG_RUNTIME_DIR=/run/user/1000 DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus"
    python = "/run/current-system/sw/bin/python3"
    sleep = "/run/current-system/sw/bin/sleep"
    cp = "/sys/fs/cgroup/user.slice/user-1000.slice/user@1000.service"

    def user_cmd(cmd):
        return f"{userenv} {cmd}"

    def launch(unit, slice_name, argv, extra=""):
        run = user_cmd(
            f"systemd-run --user --scope --quiet --unit={shlex.quote(unit)} "
            f"--slice={slice_name} {extra} {argv}"
        )
        log = f"/tmp/launch-{unit.replace(chr(92), '_')}.log"
        machine.succeed(f"setsid {run} >{shlex.quote(log)} 2>&1 </dev/null &")

    def show(unit, prop):
        return machine.succeed(
            user_cmd(f"systemctl --user show {shlex.quote(unit)} -p {prop} --value")
        ).strip()

    def assert_active(unit):
        state = machine.succeed(
            user_cmd(f"systemctl --user is-active {shlex.quote(unit)}")
        ).strip()
        assert state == "active", f"{unit}: {state}"

    def journal():
        return machine.succeed("journalctl -u systemd-oomd --no-pager")

    def read(path):
        return machine.succeed(f"cat {shlex.quote(path)}").strip()

    print("=== oomd config ===")
    oomd_conf = read("/etc/systemd/oomd.conf")
    slice_conf = read("/etc/systemd/user/slice.d/overrides.conf")
    print(oomd_conf)
    print(slice_conf)
    assert "DefaultMemoryPressureDurationSec=10s" in oomd_conf
    assert "SwapUsedLimit=60%" in oomd_conf
    assert "ManagedOOMSwap=kill" in slice_conf
    assert "ManagedOOMMemoryPressure=kill" in slice_conf
    assert "ManagedOOMMemoryPressureLimit=40%" in slice_conf
    assert "ManagedOOMMemoryPressureDurationSec=" not in slice_conf

    # orca-serve.service は本番では home-manager が ~/.config に置くため、それと同じ場所に作る。
    machine.succeed("runuser -u test -- mkdir -p /home/test/.config/systemd/user")
    machine.succeed(
        "printf '%s\\n' '[Service]' "
        "'ExecStart=/run/current-system/sw/bin/sleep 100000' "
        "> /home/test/.config/systemd/user/orca-serve.service "
        "&& chown test:users /home/test/.config/systemd/user/orca-serve.service"
    )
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
    launch("ordinary-work", "app.slice", python + " /etc/ordinary.py", "--property=MemoryHigh=32M")
    machine.sleep(2)

    print("=== oomctl ===")
    oomctl_out = machine.succeed("oomctl")
    print(oomctl_out)
    swap_part, pressure_part = oomctl_out.split("Memory Pressure Monitored CGroups:")
    app_slice_path = "/user.slice/user-1000.slice/user@1000.service/app.slice"
    assert app_slice_path in swap_part, "app.slice is not swap-monitored"
    assert app_slice_path in pressure_part, "app.slice is not pressure-monitored"

    print("=== protected units ===")
    for unit in protected_units:
        assert_active(unit)
        pref = show(unit, "ManagedOOMPreference")
        swapmax = show(unit, "MemorySwapMax")
        cg = "/sys/fs/cgroup" + show(unit, "ControlGroup")
        cg_swapmax = read(f"{cg}/memory.swap.max")
        print(f"{unit}: ManagedOOMPreference={pref} MemorySwapMax={swapmax} memory.swap.max={cg_swapmax}")
        assert pref == "omit", f"{unit}: {pref}"
        assert swapmax == "0", f"{unit}: {swapmax}"
        assert cg_swapmax == "0", f"{unit}: {cg_swapmax}"
    assert show("ordinary-work.scope", "ManagedOOMPreference") == "none"
    assert show("ordinary-work.scope", "MemorySwapMax") == "infinity"

    xattrs = machine.succeed(
        f"getfattr -R -d -m 'user.oomd.*' {cp} 2>&1 || true"
    )
    assert xattrs.count('user.oomd_omit="1"') == len(protected_units)

    print("=== ordinary work with some memory and swap ===")
    machine.sleep(14)
    assert_active("ordinary-work.scope")
    ordinary_mem = int(read(f"{cp}/app.slice/ordinary-work.scope/memory.current"))
    ordinary_swap = int(read(f"{cp}/app.slice/ordinary-work.scope/memory.swap.current"))
    ordinary_pressure = read(f"{cp}/app.slice/ordinary-work.scope/memory.pressure")
    print(f"ordinary memory={ordinary_mem} swap={ordinary_swap}\\n{ordinary_pressure}")
    assert ordinary_mem > 0 and ordinary_swap > 0
    assert "Marked " not in journal(), "oomd acted on ordinary work"

    print("=== pressure-only hog with MemoryHigh ===")
    pressure_hog = "orca_provider_orca_daemon_44cfcff9_710d_4be2_9e94_8ae773b493aa_1606_1221"
    pressure_slice = "orca_ptys_orca_daemon_44cfcff9_710d_4be2_9e94_8ae773b493aa.slice"
    t0 = time.monotonic()
    launch(
        pressure_hog,
        pressure_slice,
        python + " /etc/pressure-hog.py 220",
        "--property=MemoryHigh=64M",
    )
    state = "unknown"
    while time.monotonic() - t0 < 60:
        machine.sleep(1)
        state = show(pressure_hog + ".scope", "ActiveState")
        if state not in ("active", "activating"):
            break
    elapsed = time.monotonic() - t0
    print(f"pressure hog state={state} after {elapsed:.1f}s")
    assert state == "failed", f"pressure hog state: {state}"
    assert show(pressure_hog + ".scope", "Result") == "oom-kill"
    journal_after_pressure = journal()
    assert (
        f"Marked /user.slice/user-1000.slice/user@1000.service/{pressure_slice}/{pressure_hog}.scope "
        "for killing due to memory pressure"
    ) in journal_after_pressure
    assert "> 40.00% for > 10s with reclaim activity" in journal_after_pressure
    assert "due to memory used" not in journal_after_pressure
    for unit in protected_units + ["ordinary-work.scope"]:
        assert_active(unit)
    assert machine.succeed("systemctl is-active tailscaled.service").strip() == "active"
    assert machine.succeed("systemctl is-active user@1000.service").strip() == "active"
    print(f"pressure kill at {elapsed:.1f}s; protected units and ordinary work survived")

    print("=== swap path: highest swap scope selected, omit ignored ===")
    launch("ram-hold", "session.slice", python + " /etc/ram-hold.py 800", "--property=MemorySwapMax=0")
    launch("swap-small", "app.slice", python + " /etc/swap-hold.py 100", "--property=MemoryHigh=16M")
    machine.sleep(2)
    launch(
        "swap-big",
        "app.slice",
        python + " /etc/swap-hold.py 400",
        "--property=MemoryHigh=16M --property=ManagedOOMPreference=omit",
    )
    time.sleep(0.3)
    assert show("swap-big.scope", "ManagedOOMPreference") == "omit"
    assert 'user.oomd_omit="1"' in machine.succeed(
        f"getfattr -d -m 'user.oomd.*' {cp}/app.slice/swap-big.scope 2>&1 || true"
    )

    t0 = time.monotonic()
    swap_mark = ""
    while time.monotonic() - t0 < 30:
        time.sleep(0.5)
        j = journal()
        if "swap-big.scope" in j and "due to memory used" in j:
            swap_mark = j
            break
    assert swap_mark, "swap path did not mark swap-big.scope"
    print(swap_mark)
    assert "being more than 60.00%" in swap_mark
    assert "Path: /user.slice/user-1000.slice/user@1000.service/app.slice/swap-big.scope" in swap_mark
    assert show("swap-big.scope", "ActiveState") == "failed"
    assert show("swap-big.scope", "Result") == "oom-kill"
    assert_active("swap-small.scope")
    for unit in protected_units + ["ordinary-work.scope"]:
        assert_active(unit)
    assert machine.succeed("systemctl is-active tailscaled.service").strip() == "active"
    print("swap path selected the highest-swap scope even with omit")

    machine.succeed(user_cmd("systemctl --user stop ram-hold.scope swap-small.scope || true"))
    for _ in range(20):
        time.sleep(0.5)
        meminfo = machine.succeed("cat /proc/meminfo")
        vals = {}
        for line in meminfo.splitlines():
            key, value = line.split(":", 1)
            vals[key] = int(value.strip().split()[0])
        if vals["SwapFree"] > vals["SwapTotal"] * 0.4:
            break

    print("=== no-MemoryHigh hog: memory and swap exhaustion ===")
    assert_active("ordinary-work.scope")
    assert int(read(f"{cp}/app.slice/ordinary-work.scope/memory.swap.current")) > 0
    main_hog = "orca_provider_orca_daemon_44cfcff9_710d_4be2_9e94_8ae773b493aa_1606_1222"
    main_slice = "orca_ptys_orca_daemon_44cfcff9_710d_4be2_9e94_8ae773b493aa.slice"
    t0 = time.monotonic()
    launch(main_hog, main_slice, python + " /etc/main-hog.py")
    state = "unknown"
    while time.monotonic() - t0 < 60:
        machine.sleep(1)
        state = show(main_hog + ".scope", "ActiveState")
        if state not in ("active", "activating"):
            break
    elapsed = time.monotonic() - t0
    print(f"no-MemoryHigh hog state={state} after {elapsed:.1f}s")
    assert state == "failed", f"no-MemoryHigh hog state: {state}"
    assert show(main_hog + ".scope", "Result") == "oom-kill"
    journal_after_main = journal()
    assert (
        f"Marked /user.slice/user-1000.slice/user@1000.service/{main_slice}/{main_hog}.scope "
        "for killing due to memory used"
    ) in journal_after_main
    assert "being more than 60.00%" in journal_after_main
    for unit in protected_units + ["ordinary-work.scope"]:
        assert_active(unit)
    assert int(read(f"{cp}/app.slice/ordinary-work.scope/memory.swap.current")) > 0
    assert machine.succeed("systemctl is-active tailscaled.service").strip() == "active"
    assert machine.succeed("systemctl is-active user@1000.service").strip() == "active"
    print(f"no-MemoryHigh hog killed at {elapsed:.1f}s; all survivors active")
  '';
}
