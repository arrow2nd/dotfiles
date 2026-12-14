"""コマンド文字列を実行せずに PreToolUse の入出力を検証する。"""

import json
from pathlib import Path
import subprocess
import unittest

HOOK = Path(__file__).resolve().parents[1] / ".claude/hooks/deny-rm.sh"


def run_hook(payload, *args):
    return subprocess.run(["bash", HOOK, *args], input=json.dumps(payload),
                          capture_output=True, text=True)


class GuardTest(unittest.TestCase):
    def check_command(self, command, deny):
        with self.subTest(command=command):
            result = run_hook({"tool_name": "Bash", "tool_input": {"command": command}})
            self.assertEqual(result.returncode, 2 if deny else 0, result.stderr)
            if deny:
                self.assertIn("trash", result.stderr)

            result = run_hook({"toolCall": {"name": "run_command",
                                            "args": {"CommandLine": command}}}, "agy")
            self.assertEqual(result.returncode, 0, result.stderr)
            output = json.loads(result.stdout)
            self.assertEqual(output["decision"], "deny" if deny else "allow")
            if deny:
                self.assertIn("trash", output["reason"])

    def test_deny(self):
        for command in (
            "rm file", "/bin/rm -rf dir", "/nix/store/example/bin/rm -- file",
            r"\rm file", "'rm' file", "env rm file", "env -i FOO=1 rm file",
            "sudo -u root /usr/bin/env -- rm file", "sudo /usr/bin/rm file",
            r"find . -exec rm {} \;", "find . -execdir /bin/rm -- {} +",
            "true && rm file", "false || rm file", "true;rm file", "true\nrm file",
            "printf x | xargs -0 -n 1 rm", "xargs -I {} sudo rm {}",
            "if true; then rm file; fi", 'echo "$(rm file)"', "echo `rm file`",
            "bash -lc 'rm file'", "FOO=1 command rm file",
        ):
            self.check_command(command, True)

    def test_allow(self):
        for command in (
            "trash file", "env trash file", "echo rm", "command -v rm",
            "printf '%s' 'sudo rm file; rm file | xargs rm'", 'echo "env rm x"',
            "echo '$(rm x)'", "echo ';' rm", "echo ok # ; rm file",
            "cat <<'EOF'\nrm file\nEOF", "find . -exec echo rm {} +",
            "xargs echo rm", "git rm --cached file", "rmdir dir", "echo /bin/rm",
        ):
            self.check_command(command, False)

    def test_parse_error(self):
        for command in ("echo '", "rm file &&", "bash -c 'if true; then'", "print *.txt(N)"):
            with self.subTest(command=command):
                result = run_hook({"tool_name": "Bash", "tool_input": {"command": command}})
                self.assertEqual(result.returncode, 2)
                self.assertRegex(result.stderr, "分割.*書き直し")
                result = run_hook({"toolCall": {"name": "run_command",
                                                "args": {"CommandLine": command}}}, "agy")
                self.assertEqual(result.returncode, 0)
                output = json.loads(result.stdout)
                self.assertEqual(output["decision"], "deny")
                self.assertRegex(output["reason"], "分割.*書き直し")

    def test_unrelated_tool(self):
        result = run_hook({"toolCall": {"name": "read_file",
                                        "args": {"CommandLine": "rm x"}}}, "agy")
        self.assertEqual((result.returncode, result.stdout), (0, ""))


if __name__ == "__main__":
    unittest.main()
