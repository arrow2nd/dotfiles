{ config, pkgs, ... }:
let
  nft = "${pkgs.nftables}/bin/nft";
  clear = pkgs.writeShellScript "clear-devon" ''
    exec ${nft} -f - <<'EOF'
    flush set inet devon_access devon4
    flush set inet devon_access devon6
    EOF
  '';
  refresh = pkgs.writeShellScript "refresh-devon" ''
    set -eu -o pipefail
    ${clear}
    # tailscaled の起動直後はネットワークマップが未取得の場合がある。
    for attempt in {1..10}; do
      if rules=$(${pkgs.coreutils}/bin/timeout 3 ${config.services.tailscale.package}/bin/tailscale status --json |
        ${pkgs.python3}/bin/python3 ${./devon-peer.py}); then
        printf '%s\n' "$rules" | ${nft} -f -
        exit 0
      fi
      ${pkgs.coreutils}/bin/sleep 2
    done
    echo "Could not identify devon. Remote access remains disabled." >&2
  '';
in
{
  # trustedInterfaces と確立済み接続の許可に先立ち、応答も含めて制限する。
  networking.nftables.tables.devon_access = {
    family = "inet";
    content = ''
      set devon4 { type ipv4_addr; }
      set devon6 { type ipv6_addr; }
      chain input {
        type filter hook input priority filter - 10; policy accept;
        iifname "lo" accept
        iifname "tailscale0" ip saddr @devon4 accept
        iifname "tailscale0" ip6 saddr @devon6 accept
        tcp dport { 6768, 8080 } drop
      }
      chain output {
        type filter hook output priority filter - 10; policy accept;
        oifname "lo" accept
        oifname "tailscale0" ip daddr @devon4 accept
        oifname "tailscale0" ip6 daddr @devon6 accept
        tcp sport { 6768, 8080 } drop
      }
    '';
  };

  # nftables の再読み込みでテーブルが再作成されるため、許可先も再取得する。
  systemd.services.nftables.unitConfig.PropagatesReloadTo = "devon-access.service";
  systemd.services.devon-access = {
    description = "Allow devon to access Orca and local inference over Tailscale";
    wantedBy = [ "multi-user.target" "tailscaled.service" ];
    after = [ "nftables.service" "tailscaled.service" ];
    partOf = [ "nftables.service" "tailscaled.service" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = refresh;
      ExecReload = refresh;
      ExecStop = clear;
    };
  };
}
