{
  lib,
  pkgs,
  config,
  rootPath,
  ...
}:
with lib;
let
  cfg = config.modules.git;
  keys = import (rootPath + /keys.nix);

  workRemotes = [
    "git@paulsjob.ai:**"
    "git@vian.paulsjob.ai:**"
    "git@github.com:hyrdrocks/**"
    "git@github.com:vian-paulsjob/**"
    "https://github.com/hyrdrocks/**"
    "https://github.com/vian-paulsjob/**"
  ];

  gw = pkgs.writers.writeBashBin "gw" ''
    if [ -z "$1" ]; then
      echo "Usage: gw <branch-name>"
      echo "Example: gw feat/new-feature"
      exit 1
    fi

    branch="$1"
    dir="../''${branch//\//-}"

    git worktree add -b "$branch" "$dir"
  '';
in
{
  options.modules.git = {
    enable = mkEnableOption "git";
    email = mkOption {
      type = lib.types.str;
      default = "";
      example = "vian@idjo.cc";
    };
  };

  config = mkIf cfg.enable {
    home.packages = [ gw ];

    programs.git = {
      inherit (cfg) enable;

      ignores = [
        ".direnv/"
        "*.db"
        ".claude/settings.local.json"
        ".beads/"
        ".serena/"
        ".slim/"
        ".opencode/plans/*.md"
        ".DS_Store"
      ];

      settings = {
        user = {
          name = "Adrianus Vian Habirowo";
          inherit (cfg) email;
        };

        init = {
          defaultBranch = "master";
        };

        pull = {
          rebase = true;
        };

        url."git@paulsjob.ai:hyrdrocks/".insteadOf = "git@paulsjob.ai:";
        url."git@paulsjob.ai:vian-paulsjob/".insteadOf = "git@vian.paulsjob.ai:";

        # Sign everything with the personal key (subkey on this machine, master offline).
        user.signingKey = keys.gpg.personal;
        commit.gpgSign = true;
        tag.gpgSign = true;
      };

      # Work repos commit as the work identity with the work key. The email and key id live
      # in sops so this public repo never links the two identities.
      includes = map (url: {
        condition = "hasconfig:remote.*.url:${url}";
        path = config.sops.secrets."gitIdentity/work".path;
      }) workRemotes;
    };

    sops.secrets."gitIdentity/work" = { };

    programs.ssh = {
      enable = true;
      settings."paulsjob.ai" = {
        HostName = "github.com";
        IdentityFile = "~/.ssh/id_ed25519_paulsjob";
        IdentitiesOnly = true;
      };
      settings."vian.paulsjob.ai" = {
        HostName = "github.com";
        IdentityFile = "~/.ssh/id_ed25519_paulsjob";
        IdentitiesOnly = true;
      };
    };

    programs.diff-so-fancy = {
      enable = true;
      enableGitIntegration = true;
    };
  };
}
