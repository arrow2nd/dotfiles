"""Tailscale のネットワークマップから devon の許可ルールを生成する。"""

import hashlib
import ipaddress
import json
import sys

# devon の tailscale status --json に含まれる Self.ID の SHA-256（改行なし）。
DEVON_ID_HASH = "f58c9929ab09856b2e79843fdcf655de7cab75b7f082a1320fd6225b7e01c6f3"


def rules(status):
    if status["BackendState"] != "Running":
        raise ValueError
    (peer,) = [
        p
        for p in status["Peer"].values()
        if p.get("InNetworkMap") is True
        and not p.get("Expired")
        and hashlib.sha256(p["ID"].encode()).hexdigest() == DEVON_ID_HASH
    ]
    addresses = peer["TailscaleIPs"]
    if not isinstance(addresses, list) or not addresses:
        raise ValueError
    result = []
    for address in addresses:
        if not isinstance(address, str) or "%" in address:
            raise ValueError
        ip = ipaddress.ip_address(address)
        result.append(f"add element inet devon_access devon{ip.version} {{ {ip} }}")
    return result


if __name__ == "__main__":
    try:
        print(*rules(json.load(sys.stdin)), sep="\n")
    except (ValueError, KeyError, TypeError, AttributeError):
        sys.exit(1)
