{
  inputs,
  lib,
  pkgs,
  config,
  rootPath,
  ...
}:
with lib;
let
  cfg = config.modules.sops;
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
