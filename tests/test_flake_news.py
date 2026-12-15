import runpy
import unittest
from pathlib import Path

render = runpy.run_path(Path(__file__).resolve().parents[1] / ".github/scripts/flake_news.py")["render"]
NEWS = {"id": "a", "time": "2026-01-01T00:00:00+00:00", "message": "Update\n```sh\nexample\n```"}


class FlakeNewsTest(unittest.TestCase):
    def test_new_for_some_hosts(self):
        before = {"devon": [NEWS]}
        after = {host: [NEWS] for host in ("devon", "scottish", "bengal")}
        body = render("Lock changes", before, after)
        self.assertTrue(body.startswith("Lock changes\n"))
        self.assertIn("2026-01-01 · bengal, scottish", body)
        self.assertNotIn("devon", body)
        self.assertEqual(body.count("Update"), 1)
        self.assertIn("````text", body)
        self.assertEqual(render(body, before, after), body)

    def test_no_new_entries(self):
        after = {"devon": [NEWS]}
        body = render(render("Lock", {}, after), after, after)
        self.assertIn("ありません", body)
        self.assertNotIn("Update", body)

    def test_body_limit(self):
        body = render("Lock", {}, {"devon": [dict(NEWS, message="x" * 66000)]})
        self.assertLess(len(body), 65536)
        self.assertIn("省略", body)
