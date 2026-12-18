{ lib, ... }:
{
  imports = [
    ../../home/common
    ../../home/darwin
  ];

  programs.ssh.enable = lib.mkForce false;

  llmAgents.enableNonClaude = false;
}
