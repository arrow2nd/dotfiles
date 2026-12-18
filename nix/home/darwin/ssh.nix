{ config, lib, osConfig, ... }:
let
  # macOS の 1Password agent ソケット（パスにスペースを含むため ssh_config 上で quote が必要）
  onePassSock = "\"${config.home.homeDirectory}/Library/Group Containers/2BUA8C4S2C.com.1password/t/agent.sock\"";
in
{
  # 1Password を使わないホストでは macOS 標準の ssh-agent（SSH_AUTH_SOCK）に任せる
  programs.ssh.settings."*".identityAgent = lib.mkIf osConfig.onePassword.enable onePassSock;
}
