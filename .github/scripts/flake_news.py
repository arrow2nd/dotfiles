"""更新前後の Home Manager News をホストごとに比較し、PR 本文に追記する。"""

import json
from pathlib import Path
import re
import subprocess
import sys

MARKER = "<!-- home-manager-news -->"
EXTRACT = """
builtins.mapAttrs (_: host:
  builtins.concatMap (user:
    map (e: { inherit (e) id time message; })
      (builtins.filter (e: e.condition) user.news.entries)
  ) (builtins.attrValues host.config.home-manager.users))
"""


def evaluate(lock):
    result = {}
    for output in ("nixosConfigurations", "darwinConfigurations"):
        raw = subprocess.check_output([
            "nix", "eval", "--no-update-lock-file", "--reference-lock-file",
            str(lock.resolve()), "--json", f"./nix#{output}", "--apply", EXTRACT,
        ])
        result.update(json.loads(raw))
    return result


def render(body, before, after):
    entries = {}
    for host, items in after.items():
        known = {item["id"] for item in before.get(host, [])}
        for item in items:
            if item["id"] not in known:
                key = (item["time"], item["message"].strip())
                entries.setdefault(key, set()).add(host)

    base = body.split(MARKER, 1)[0].rstrip()
    text = f"{base}\n\n{MARKER}\n## Home Manager News\n"
    if not entries:
        return text + "\n今回の更新で新たに対象となるお知らせはありません。\n"
    for (date, message), hosts in sorted(entries.items(), reverse=True):
        # News 内の Markdown やメンションはプレーンテキストとして表示する。
        fence = "`" * max(3, 1 + max(map(len, re.findall(r"`+", message)), default=0))
        block = f"\n### {date[:10]} · {', '.join(sorted(hosts))}\n\n{fence}text\n{message}\n{fence}\n"
        if len(text + block) > 65000:
            return text + "\n残りは本文の上限のため省略しました。各端末で `home-manager news` を確認してください。\n"
        text += block
    return text


if __name__ == "__main__":
    old, new, body = map(Path, sys.argv[1:])
    body.write_text(render(body.read_text(), evaluate(old), evaluate(new)))
