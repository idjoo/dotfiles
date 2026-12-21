{
  lib,
  pkgs,
  config,
  inputs,
  hostName,
  ...
}:
with lib;
let
  cfg = config.modules.ssh;
  ssh = "${config.home.homeDirectory}/.ssh";
in
{
  imports = [
    inputs.sops-nix.homeManagerModules.sops
  ];

  options.modules.ssh = {
    enable = mkEnableOption "ssh";
  };

  config = mkIf cfg.enable {
    home.file.".local/bin/git-ssh" = {
      source = ./git-ssh.sh;
      executable = true;
    };

    programs.git.settings.core.sshCommand =
      lib.mkDefault "${config.home.homeDirectory}/.local/bin/git-ssh";

    programs.ssh = {
      inherit (cfg) enable;
      enableDefaultConfig = false;

      settings = {
        "*" = {
          AddKeysToAgent = "yes";
          # Every device has its own keys, so nothing needs the agent forwarded; forwarding
          # it lets any host you log in to use your keys while you're connected.
          ForwardAgent = false;
        };
      };
    };

    # Per-device keys, generated here and never copied anywhere:
    #   ~/.ssh/id_ed25519  personal (login everywhere, Gitea, GitHub idjoo, GitLab idjo)
    #   ~/.ssh/id_ed25519_paulsjob  work (GitHub vian-paulsjob only)
    # A key whose comment doesn't name this host was copied from elsewhere (or is the old
    # sops symlink), so it's set aside and replaced. Register new public keys in keys.nix.
    # A service ordered after sops-nix, so a stale sops symlink can't be re-created over
    # the new key.
    systemd.user.services.ssh-device-keys = {
      Unit = {
        Description = "Generate this device's SSH keys";
        After = [ "sops-nix.service" ];
      };
      Service = {
        Type = "oneshot";
        RemainAfterExit = true;
        ExecStart = "${pkgs.writeShellScript "ssh-device-keys" ''
          set -eu
          gen() {
            f="$1"; comment="$2"
            if [ -e "$f" ] || [ -L "$f" ]; then
              if [ "$(cut -d' ' -f3- "$f.pub" 2>/dev/null)" = "$comment" ]; then return 0; fi
              if [ -L "$f" ]; then
                rm -f "$f" "$f.pub"
              else
                mv "$f" "$f.retired-$(date +%F)"
                if [ -e "$f.pub" ]; then mv "$f.pub" "$f.pub.retired-$(date +%F)"; fi
              fi
            fi
            ${pkgs.openssh}/bin/ssh-keygen -q -t ed25519 -N "" -C "$comment" -f "$f"
            echo "New SSH key $f: $(cat "$f.pub")"
          }
          mkdir -p ${ssh}
          chmod 700 ${ssh}
          gen ${ssh}/id_ed25519 "idjo@${hostName}"
          gen ${ssh}/id_ed25519_paulsjob "paulsjob@${hostName}"
        ''}";
      };
      Install.WantedBy = [ "default.target" ];
    };

    programs.keychain = {
      enable = true;
      keys = [
        "id_ed25519"
        "id_ed25519_paulsjob"
      ];
    };
  };
}
