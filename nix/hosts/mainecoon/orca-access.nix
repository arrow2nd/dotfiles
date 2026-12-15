{ ... }:
{
  # Orca は Tailscale 経由でのみ公開し、LAN からの接続と応答を遮断する。
  networking.nftables.tables.orca_access = {
    family = "inet";
    content = ''
      chain input {
        type filter hook input priority filter - 10; policy accept;
        iifname { "lo", "tailscale0" } accept
        tcp dport 6768 drop
      }
      chain output {
        type filter hook output priority filter - 10; policy accept;
        oifname { "lo", "tailscale0" } accept
        tcp sport 6768 drop
      }
    '';
  };
}
