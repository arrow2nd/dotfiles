"""既存フックの順序を維持し、dotfiles 側で管理する設定を反映する。"""

import json
import os
from pathlib import Path
import shlex
import sys
import tempfile


def update(path, merge):
    if path.is_symlink():
        raise ValueError(f"設定ファイルがシンボリックリンクです: {path}")
    path.parent.mkdir(parents=True, exist_ok=True)
    original = path.read_bytes() if path.exists() else None
    settings = json.loads(original) if original is not None else {}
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


def merge_hooks(settings, hooks):
    for event, groups in hooks.items():
        existing = settings.setdefault("hooks", {}).setdefault(event, [])
        # Codex は配列の位置を承認情報に使うため、末尾にだけ追加する。
        for group in groups:
            if group not in existing:
                existing.append(group)


home = Path.home()
claude = json.loads(Path(sys.argv[1]).read_text())
hooks = claude.pop("hooks")


def merge_claude(settings):
    settings.update(claude)
    merge_hooks(settings, hooks)


def merge_codex(settings):
    # Claude 固有の Bash フックを Codex へコピーしない。
    guard = {"type": "command", "command": "bash ~/.claude/hooks/deny-rm.sh"}
    merge_hooks(settings, {"PreToolUse": [{"matcher": "Bash", "hooks": [guard]}]})


def merge_agy(settings):
    script = shlex.quote(str(home / ".claude/hooks/deny-rm.sh"))
    settings["dotfiles-deny-rm"] = {
        "PreToolUse": [{
            "matcher": "run_command",
            "hooks": [{"type": "command", "command": f"bash {script} agy"}],
        }]
    }


update(home / ".claude/settings.json", merge_claude)
update(home / ".codex/hooks.json", merge_codex)
update(home / ".gemini/config/hooks.json", merge_agy)
