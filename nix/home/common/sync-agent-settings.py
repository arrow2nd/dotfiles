"""既存フックの順序を維持し、dotfiles 側で管理する設定を反映する。"""

import json
import os
from pathlib import Path
import shlex
import sys
import tempfile


def update(path, merge, initial=None):
    if path.is_symlink():
        raise ValueError(f"設定ファイルがシンボリックリンクです: {path}")
    path.parent.mkdir(parents=True, exist_ok=True)
    original = path.read_bytes() if path.exists() else None
    settings = json.loads(original) if original is not None else dict(initial or {})
    merge(settings)
    if original is not None and settings == json.loads(original):
        return
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as tmp:
        tmp.write((json.dumps(settings, ensure_ascii=False, indent=2) + "\n").encode())
    if path.exists():
        if path.read_bytes() != original:
            raise RuntimeError(f"設定が同期中に変更されました: {path}")
        os.chmod(tmp.name, path.stat().st_mode & 0o777)
    os.replace(tmp.name, path)


def merge_defaults(settings, defaults):
    for key, value in defaults.items():
        if key not in settings:
            settings[key] = value
        elif isinstance(settings[key], dict) and isinstance(value, dict):
            merge_defaults(settings[key], value)


def merge_permissions(local, managed):
    # 同じルールは deny、ask、allow の順で一度だけ残す。
    seen = set()
    for key in ("deny", "ask", "allow"):
        if key not in local and key not in managed:
            continue
        rules = local.get(key, []) + managed.get(key, [])
        local[key] = [rule for rule in dict.fromkeys(rules) if rule not in seen]
        seen.update(local[key])


home = Path.home()
script = shlex.quote(str(home / ".claude/hooks/deny-rm.sh"))
guard = "bash ~/.claude/hooks/deny-rm.sh"
managed = json.loads(Path(sys.argv[1]).read_text())
claude = managed.copy()
hooks = claude.pop("hooks")
permissions = claude.pop("permissions")
# 端末で未指定の自動承認設定は、新規作成時だけ反映する。
claude.pop("skipAutoPermissionPrompt", None)


def guard_group(matcher, command):
    return {"matcher": matcher, "hooks": [{"type": "command", "command": command}]}


def merge_hooks(events, hooks, current, legacy):
    for event, groups in hooks.items():
        existing = events.setdefault(event, [])
        for group in groups:
            if group in existing:
                continue
            # Codex の承認情報は配列位置に依存する。既知の単独フックだけ同じ位置で更新する。
            if event == "PreToolUse" and group == current and legacy in existing:
                existing[existing.index(legacy)] = group
            else:
                existing.append(group)


def merge_claude(settings):
    merge_permissions(settings.setdefault("permissions", {}), permissions)
    merge_defaults(settings, claude)
    merge_hooks(settings.setdefault("hooks", {}), hooks,
                guard_group("Bash", guard), guard_group("Bash", f"bash {script}"))


def merge_codex(settings):
    # Claude 固有の Bash フックを Codex へコピーしない。
    group = guard_group("Bash", guard)
    merge_hooks(settings.setdefault("hooks", {}), {"PreToolUse": [group]},
                group, guard_group("Bash", f"bash {script}"))


def merge_agy(settings):
    group = guard_group("run_command", f"bash {script} agy")
    merge_hooks(settings.setdefault("dotfiles-deny-rm", {}), {"PreToolUse": [group]},
                group, guard_group("run_command", f"{guard} agy"))


update(home / ".claude/settings.json", merge_claude, initial=managed)
update(home / ".codex/hooks.json", merge_codex)
update(home / ".gemini/config/hooks.json", merge_agy)
