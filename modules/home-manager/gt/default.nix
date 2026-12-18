{
  lib,
  pkgs,
  config,
  ...
}:
with lib;
let
  cfg = config.modules.gt;
  secret = config.sops.secrets.${cfg.tokenSecret};
in
{
  options.modules.gt = {
    enable = mkEnableOption "gt login to git.idjo.cc";

    tokenSecret = mkOption {
      type = types.str;
      example = "apiKeys/giteaDragon";
      description = "sops secret holding this host's Gitea personal access token.";
    };
  };

  # Gitea (git.idjo.cc): gt (also used by T3 Code) logs in with the host's personal
  # access token from sops. gt keeps its own credential store, so a oneshot logs it
  # in from the secret after sops-nix has decrypted it.
  config = mkIf cfg.enable {
    modules.sops.enable = true;
    sops.secrets.${cfg.tokenSecret} = { };

    systemd.user.services.gt-login = {
      Unit = {
        Description = "Log gt in to git.idjo.cc with the sops token";
        After = [ "sops-nix.service" ];
        Requires = [ "sops-nix.service" ];
        X-Restart-Triggers = [ (builtins.hashFile "sha256" config.sops.defaultSopsFile) ];
      };
      Service = {
        Type = "oneshot";
        ExecStart = "${pkgs.writeShellScript "gt-login" ''
          ${pkgs.gitea-cli}/bin/gt auth login --host https://git.idjo.cc --with-token \
            --credential-store file --yes < ${secret.path}
        ''}";
      };
      Install.WantedBy = [ "default.target" ];
    };
  };
}
