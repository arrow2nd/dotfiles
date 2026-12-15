"""一時 HOME で Takumi Guard の設定同期を検証する。"""

import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

SYNC = Path(__file__).resolve().parents[1] / "nix/home/linux/sync-takumi-guard.py"


class TakumiGuardTest(unittest.TestCase):
    def setUp(self):
        self.home = Path(self.enterContext(tempfile.TemporaryDirectory(prefix="takumi test ")))
        self.secret = self.home / "token"
        self.secret.write_text("example+token/=\n")
        self.npm = self.home / ".npmrc"
        self.pip = self.home / ".config/pip/pip.conf"
        self.netrc = self.home / ".netrc"
        self.configs = [self.npm, self.pip, self.netrc]

    def sync(self, success=True):
        result = subprocess.run([sys.executable, "-I", SYNC, self.secret],
                                env=dict(os.environ, HOME=str(self.home)),
                                text=True, capture_output=True)
        self.assertEqual(result.returncode == 0, success, result.stderr)
        for sensitive in ["example", "old-secret"]:
            self.assertNotIn(sensitive, result.stdout + result.stderr)

    def test_preserve_and_rotate(self):
        self.npm.write_text("@org:registry=https://other/\nregistry = old\n"
                            "//npm.flatt.tech/:_authToken=old-secret\n")
        self.pip.parent.mkdir(parents=True)
        self.pip.write_text("[install]\nindex-url = other\n[global]\n# local\n"
                            "index_url: old-secret\ntimeout=9\n")
        other = ("# golang.flatt.tech\nmachine mirror.golang.flatt.tech login user password xyz\n"
                 'machine other login "a b" password machine\n')
        tail = ("machine foo login other password xyz\n"
                "macdef test\nmachine golang.flatt.tech login dummy password xyz\n\n"
                "default login default password xyz\n")
        self.netrc.write_text(other + "machine golang.flatt.tech\n  login old\n"
                              "  password old-secret " + tail)
        self.sync()
        self.assertEqual(self.npm.read_text(), "@org:registry=https://other/\n"
                         "registry=https://npm.flatt.tech/\n//npm.flatt.tech/:_authToken=example+token/=\n")
        self.assertEqual(self.pip.read_text(), "[install]\nindex-url = other\n[global]\n# local\n"
                         "index-url = https://token:example%2Btoken%2F%3D@pypi.flatt.tech/simple/\ntimeout=9\n")
        self.assertEqual(self.netrc.read_text(), other + "machine golang.flatt.tech\n"
                         "  login token\n  password example+token/= " + tail)
        for path in self.configs:
            self.assertEqual(path.stat().st_mode & 0o777, 0o600)
        before = [(p.read_bytes(), p.stat().st_ino) for p in self.configs]
        self.sync()
        self.assertEqual(before, [(p.read_bytes(), p.stat().st_ino) for p in self.configs])

    def test_missing_then_present(self):
        self.secret = self.home / "absent"
        self.sync()
        self.assertEqual(self.npm.read_text(), "registry=https://npm.flatt.tech/\n")
        self.assertIn("https://pypi.flatt.tech/simple/", self.pip.read_text())
        self.assertFalse(self.netrc.exists())
        self.netrc.write_text("default login other password other\n")
        self.secret.write_text("example")
        self.sync()
        self.assertTrue(self.netrc.read_text().startswith("machine golang.flatt.tech "))
        before = [p.read_bytes() for p in self.configs]
        self.secret.write_text("")
        self.sync()
        self.assertEqual(before, [p.read_bytes() for p in self.configs])

    def test_invalid_files(self):
        self.npm.write_text("save-exact=true\n")
        for invalid in ["machine golang.flatt.tech login old-secret\n",
                        "machine host old-secret\n",
                        "machine golang.flatt.tech login x password old-secret\n" * 2]:
            self.netrc.write_text(invalid)
            self.sync(success=False)
            self.assertEqual(self.netrc.read_text(), invalid)
        self.netrc.write_text("")
        self.pip.parent.mkdir(parents=True)
        self.pip.write_text("[global]\nindex-url = old-secret\n  continuation\n")
        self.sync(success=False)
        self.assertEqual(self.npm.read_text(), "save-exact=true\n")

    def test_symlink(self):
        self.netrc.symlink_to(self.secret)
        self.sync(success=False)
        self.assertFalse(self.npm.exists())
        self.assertTrue(self.netrc.is_symlink())

    def test_injection(self):
        self.secret.write_text("example\nregistry=other")
        self.sync(success=False)
        self.assertFalse(self.npm.exists())
