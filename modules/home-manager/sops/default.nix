{
  inputs,
  lib,
  pkgs,
  config,
  rootPath,
  hostName,
  ...
}:
with lib;
let
  cfg = config.modules.sops;

  identity =
    {
      dog = "idjo";
      dragon = "idjo";
    }
    ."${hostName}";
in
{
  imports = [
    inputs.sops-nix.homeManagerModules.sops
  ];

  options.modules.sops = {
    enable = mkEnableOption "sops";
  };

  config = mkIf cfg.enable {
    sops = {
      defaultSopsFile = rootPath + /secrets/config.yaml;
      defaultSopsFormat = "yaml";

      age = {
        keyFile = "${config.xdg.configHome}/sops/age/keys.txt";
      };

      # Legacy shared SSH key, kept beside the per-device keys until every device's new
      # key is registered (see keys.nix ssh.legacy). ~/.ssh/id_ed25519 is now per-device.
      secrets."sshKeys/${identity}/id_ed25519" = {
        mode = "0600";
        path = "${config.home.homeDirectory}/.ssh/legacy_idjo";
      };

      secrets."sshKeys/${identity}/id_ed25519.pub" = {
        mode = "0644";
        path = "${config.home.homeDirectory}/.ssh/legacy_idjo.pub";
      };

      secrets."serviceAccounts/ai" = {
        mode = "0600";
      };

      secrets."serviceAccounts/ai.bak" = {
        mode = "0600";
      };
    };

    # Fix sops-nix LaunchAgent on macOS: include both nix-provided getconf and
    # Apple system tools (hdiutil, etc.) used by sops-install-secrets.
    launchd.agents.sops-nix.config.EnvironmentVariables.PATH = lib.mkIf pkgs.stdenv.hostPlatform.isDarwin (
      lib.mkForce "${pkgs.darwin.system_cmds}/bin:/usr/bin:/bin:/usr/sbin:/sbin"
    );
  };
}
