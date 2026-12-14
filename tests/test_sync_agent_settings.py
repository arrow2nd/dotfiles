"""一時 HOME で設定のマージと再同期を検証する。"""

import json
import os
from pathlib import Path
import shlex
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
SYNC = ROOT / "nix/home/common/sync-agent-settings.py"
GUARD = "bash ~/.claude/hooks/deny-rm.sh"


def group(command, matcher="Bash"):
    return {"matcher": matcher, "hooks": [{"type": "command", "command": command}]}


class SyncTest(unittest.TestCase):
    def setUp(self):
        self.home = Path(tempfile.mkdtemp(prefix="agent settings "))
        self.addCleanup(subprocess.run, ["trash", str(self.home)], check=True)

    def sync(self, source=ROOT / ".claude/settings.json"):
        subprocess.run([sys.executable, SYNC, source],
                       env=dict(os.environ, HOME=str(self.home)), check=True)

    def test_existing_implicit_permissions(self):
        path = self.home / ".claude/settings.json"
        path.parent.mkdir()
        path.write_text(json.dumps({"permissions": {"deny": ["local"]}}))
        self.sync()
        actual = json.loads(path.read_text())
        self.assertNotIn("defaultMode", actual["permissions"])
        self.assertNotIn("skipAutoPermissionPrompt", actual)
        self.assertEqual(actual["permissions"]["deny"], ["local"])
        path.write_text("{}")
        self.sync()
        self.assertNotIn("defaultMode", json.loads(path.read_text())["permissions"])

    def test_initial_sync(self):
        self.sync()
        actual = json.loads((self.home / ".claude/settings.json").read_text())
        self.assertEqual(actual, json.loads((ROOT / ".claude/settings.json").read_text()))

    def test_sync(self):
        home = self.home
        source = home / "managed.json"
        managed = json.loads((ROOT / ".claude/settings.json").read_text())
        managed["permissions"].update(allow=["A", "B", "C", "D"], deny=["E"], ask=["F"])
        source.write_text(json.dumps(managed))
        absolute = "bash " + shlex.quote(str(home / ".claude/hooks/deny-rm.sh"))
        targets = [
            (".claude/settings.json", "hooks", group(absolute), group(GUARD)),
            (".codex/hooks.json", "hooks", group(absolute), group(GUARD)),
            (".gemini/config/hooks.json", "dotfiles-deny-rm",
             group(GUARD + " agy", "run_command"), group(absolute + " agy", "run_command")),
        ]
        expected = {}
        for filename, key, old, new in targets:
            path = home / filename
            path.parent.mkdir(parents=True)
            other = [group("orca"), old, group("echo " + GUARD), group(GUARD + " --custom")]
            data = {key: {"PreToolUse": other, "Stop": [group("local")]}, "local": True}
            if filename.startswith(".claude"):
                data.update(permissions={"allow": ["A", "E", "F"], "deny": ["B", "B"],
                                         "ask": ["C"], "defaultMode": "plan",
                                         "additionalDirectories": ["/local"]},
                            enabledPlugins={"local": True}, skipAutoPermissionPrompt=False)
            path.write_text(json.dumps(data))
            other[1] = new
            expected[path] = (key, data)

        self.sync(source)
        for path, (key, data) in expected.items():
            actual = json.loads(path.read_text())
            self.assertEqual(actual[key], data[key])
            self.assertTrue(actual["local"])
            if key == "hooks" and path.name == "settings.json":
                self.assertEqual(actual["permissions"], {
                    "allow": ["A", "D"], "deny": ["B", "E"], "ask": ["C", "F"],
                    "defaultMode": "plan", "additionalDirectories": ["/local"]})
                self.assertTrue(actual["enabledPlugins"]["local"])
                self.assertFalse(actual["skipAutoPermissionPrompt"])
            else:
                self.assertEqual(actual, data)
        before = [(p.read_bytes(), p.stat().st_ino) for p in expected]
        self.sync(source)
        self.assertEqual(before, [(p.read_bytes(), p.stat().st_ino) for p in expected])


if __name__ == "__main__":
    unittest.main()
