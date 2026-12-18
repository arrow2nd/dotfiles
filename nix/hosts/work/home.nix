{ lib, ... }:
{
  imports = [
    ../../home/common
    ../../home/darwin
    ../../home/common/safe-chain.nix
  ];

  programs.ssh.enable = lib.mkForce false;

  llmAgents.enableNonClaude = false;
}
