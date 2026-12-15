"""devon のパッケージ管理設定で Takumi Guard の項目だけを更新する。"""

import configparser
import os
from pathlib import Path
import re
import stat
import sys
import tempfile
from urllib.parse import quote


def npmrc(text, token):
    settings = {"registry": "https://npm.flatt.tech/"}
    if token:
        settings["//npm.flatt.tech/:_authToken"] = token
    for name, value in settings.items():
        line = f"{name}={value}\n"
        pattern = rf"(?m)^[ \t]*{re.escape(name)}[ \t]*=.*(?:\n|$)"
        text, count = re.subn(pattern, lambda _: line, text)
        if not count:
            text = line + text
    return text


def pip_conf(text, token):
    auth = f"token:{quote(token, safe='')}@" if token else ""
    url = f"https://{auth}pypi.flatt.tech/simple/"
    line = f"index-url = {url}\n"
    section = re.search(r"(?m)^[ \t]*\[global\].*(?:\n|$)", text)
    if not section:
        result = "[global]\n" + line + text
    else:
        rest = text[section.end():]
        end = re.search(r"(?m)^[ \t]*\[", rest)
        body = rest[:end.start()] if end else rest
        pattern = r"(?im)^([ \t]*)index[-_]url[ \t]*[:=].*(?:\n|$)"
        updated, count = re.subn(pattern, lambda m: m[1] + line, body)
        if not count:
            updated = line + body
        result = text[:section.end()].rstrip("\n") + "\n" + updated + rest[len(body):]

    # 複数行の値や曖昧なセクション境界で無関係の設定を書き換えない。
    def parse(data):
        cfg = configparser.RawConfigParser()
        cfg.read_string(data)
        return {section: dict(cfg.items(section)) for section in cfg.sections()}

    before = parse(text)
    settings = before.setdefault("global", {})
    settings.pop("index_url", None)
    settings["index-url"] = url
    if parse(result) != before:
        raise ValueError
    return result


def netrc(text, token):
    # 行単位ではなくキーと値の組を読み、他ホストやコメントをそのまま残す。
    host = "golang.flatt.tech"
    key = re.compile(r"\s*([^#\s]\S*)\s*")
    word = re.compile(r'"(?:[^"\\]|\\.)*"|(?:[^"\s\\]|\\.)+')
    offset = 0
    macro = target = found = False
    fields = {}
    for line in text.splitlines(keepends=True):
        start = offset
        offset += len(line)
        if macro:
            macro = line not in ("\n", "\r\n")
            continue
        pos = 0
        while match := key.match(line, pos):
            name = match[1]
            pos = match.end()
            if name == "default":
                target = False
                continue
            value = word.match(line, pos)
            if not value or (line[value.end():] and not line[value.end()].isspace()):
                raise ValueError
            pos = value.end()
            if name == "macdef":
                target = False
                macro = True
                break
            if name == "machine":
                target = value[0].strip('"') == host
                if target and found:
                    raise ValueError
                if target:
                    found = True
                    fields[name] = (start + value.start(), start + value.end())
            elif name not in ("login", "password", "account", "user"):
                raise ValueError
            elif target and name != "account":
                if name == "user" or name in fields:
                    raise ValueError
                fields[name] = (start + value.start(), start + value.end())

    if not found:
        return f"machine {host} login token password {token}\n" + text
    replacements = {"machine": host, "login": "token", "password": token}
    if fields.keys() != replacements.keys():
        raise ValueError
    for name, (start, end) in reversed(fields.items()):
        text = text[:start] + replacements[name] + text[end:]
    return text


def read(path):
    try:
        info = path.lstat()
    except FileNotFoundError:
        return None
    if not stat.S_ISREG(info.st_mode) or info.st_uid != os.getuid() or info.st_nlink != 1:
        raise ValueError
    return path.read_bytes()


def sync(home, secret):
    try:
        token = secret.read_text().rstrip("\n")
    except (FileNotFoundError, PermissionError):
        token = ""
    if token and not re.fullmatch(r"[a-zA-Z0-9._~+/=-]+", token):
        raise ValueError
    # opnix が利用できない場合は初回の npm/pip 用に認証なしの URL だけを設定する。
    if not token:
        print("Takumi Guard: トークンを取得できないため既存設定を維持します。", file=sys.stderr)

    # 全件の形式を検証してから、ファイルごとに同一ファイルシステム内で置換する。
    changes = {}
    for name, merge in ((".npmrc", npmrc), (".config/pip/pip.conf", pip_conf), (".netrc", netrc)):
        path = home / name
        if not token and (merge is netrc or path.exists() or path.is_symlink()):
            continue
        old = read(path)
        text = (old or b"").decode()
        new = merge(text, token).encode()
        if old != new or stat.S_IMODE(path.stat().st_mode) != 0o600:
            changes[path] = (old, new)
    for path, (old, new) in changes.items():
        path.parent.mkdir(parents=True, exist_ok=True)
        with tempfile.TemporaryDirectory(dir=path.parent) as directory:
            tmp = Path(directory) / "config"
            tmp.touch(mode=0o600, exist_ok=False)
            tmp.write_bytes(new)
            if read(path) != old:
                raise ValueError
            os.replace(tmp, path)


if __name__ == "__main__":
    try:
        sync(Path.home(), Path(sys.argv[1]))
    except (OSError, ValueError, configparser.Error):
        sys.exit("Takumi Guard: 設定の形式・権限・同時変更を確認してください。")
