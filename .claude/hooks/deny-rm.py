"""シェルの構文木から、静的に判別できる rm の呼び出しを検出する。"""

import json
import os
import re
import subprocess
import sys

# 次の引数を値として消費するオプション
OPTIONS = {
    "env": "-u --unset -C --chdir -S --split-string --argv0 -a",
    "sudo": "-u --user -g --group -h --host -p --prompt -C --close-from -D --chdir -R --chroot -r --role -t --type -T --command-timeout",
    "xargs": "-a --arg-file -d --delimiter -E -I -L -n --max-args -P --max-procs -s --max-chars --process-slot-var",
    "exec": "-a",
    "command": "",
    "nohup": "",
}


def word(parts):
    # 展開は行わない。変数を含む引数も位置を維持する。
    value = ""
    for part in parts:
        kind = part["Type"]
        if kind == "Lit":
            value += re.sub(r"\\(.)", r"\1", part["Value"])
        elif kind == "SglQuoted":
            value += part["Value"]
        elif kind == "DblQuoted":
            value += word(part.get("Parts", []))
        else:
            value += "$"
    return value


def invokes_rm(args):
    while args:
        name = os.path.basename(args[0])
        args = args[1:]
        if name == "rm":
            return True
        if name == "find":
            return any(invokes_rm(args[i + 1:]) for i, arg in enumerate(args)
                       if arg in ("-exec", "-execdir", "-ok", "-okdir"))
        if name in ("sh", "bash", "zsh", "dash"):
            for i, arg in enumerate(args):
                if not arg.startswith("-") or arg == "--":
                    break
                if re.fullmatch("-[a-zA-Z]*c[a-zA-Z]*", arg) and i + 1 < len(args):
                    return contains_rm(args[i + 1])
            return False
        if name not in OPTIONS:
            return False
        while args and args[0].startswith("-"):
            option = args[0]
            if option == "--":
                args = args[1:]
                break
            if name == "command" and option in ("-v", "-V"):
                return False
            args = args[2:] if option in OPTIONS[name].split() else args[1:]
        if name in ("env", "sudo"):
            while args and "=" in args[0]:
                args = args[1:]
    return False


def inspect(node):
    if isinstance(node, list):
        return any(map(inspect, node))
    if isinstance(node, dict):
        if node.get("Type") == "CallExpr":
            if invokes_rm([word(arg["Parts"]) for arg in node.get("Args", [])]):
                return True
        return any(map(inspect, node.values()))
    return False


def contains_rm(command):
    # 引用、コメント、ヒアドキュメントと実行されるコマンド置換を区別する。
    result = subprocess.run(["shfmt", "-ln", "bash", "--to-json"],
                            input=command, text=True, capture_output=True, check=True)
    return inspect(json.loads(result.stdout))


if __name__ == "__main__":
    event = json.load(sys.stdin)
    agy = sys.argv[1:] == ["agy"]
    if agy:
        call = event["toolCall"]
        if call["name"] != "run_command":
            sys.exit(0)
        command = call["args"]["CommandLine"]
    else:
        command = event["tool_input"]["command"]

    try:
        denied = contains_rm(command)
    except (subprocess.CalledProcessError, OSError, json.JSONDecodeError):
        reason = "シェル構文を解析できません。コマンドを分割するか Bash 構文に書き直してください。"
    else:
        if not denied:
            if agy:
                print('{"decision":"allow"}')
            sys.exit(0)
        reason = "rm は使わず trash を使う（誤削除時に復元可能にするため）"

    if agy:
        print(json.dumps({"decision": "deny", "reason": reason}))
    else:
        print(reason, file=sys.stderr)
        sys.exit(2)
