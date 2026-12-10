{
  pkgs,
  lib,
  config,
  rootPath,
  ...
}:
with lib;
let
  cfg = config.modules.gpg;
  gpg = "${pkgs.gnupg}/bin/gpg";

  # Secret keys (from sops) this machine signs with. The personal one holds subkeys only;
  # its master is offline. `legacy` is the retired 13B5970690A5C692, kept only until the
  # pass store is migrated to Vaultwarden.
  secretKeys = [
    "personal"
    "work"
  ]
  ++ optional cfg.legacy "idjo";

  # Warn before any of my subkeys expires (renewing needs the offline master).
  expiryCheck = pkgs.writeShellScript "gpg-expiry-check" ''
    set -eu
    export GNUPGHOME="${config.programs.gpg.homedir}"
    now=$(date +%s)
    soon=$((now + ${toString cfg.expiryWarning.days} * 86400))
    ${gpg} --with-colons --list-secret-keys | ${pkgs.gawk}/bin/awk -F: -v soon="$soon" -v now="$now" '
      $1 == "sec" || $1 == "ssb" { if ($7 != "" && $7 < soon && $7 > now) print $5, strftime("%Y-%m-%d", $7) }
    ' | while read -r key date; do
      msg="GPG key $key expires on $date. Extend it with the offline master."
      echo "$msg" >&2
      ${pkgs.libnotify}/bin/notify-send -u critical "GPG key expiring" "$msg" || true
    done
  '';
in
{
  options.modules.gpg = {
    enable = mkEnableOption "gpg";
    legacy = mkOption {
      type = types.bool;
      default = true;
      description = "Also import the retired 13B5970690A5C692 key (needed to read the old pass store).";
    };
    expiryWarning = {
      enable = mkEnableOption "a daily warning before GPG subkeys expire";
      days = mkOption {
        type = types.int;
        default = 60;
      };
    };
  };

  config = mkIf cfg.enable {
    programs.gpg = {
      enable = cfg.enable;
      homedir = "${config.xdg.dataHome}/gnupg";
      mutableKeys = true;
      mutableTrust = true;
      settings = { };
    };

    # Git signs from processes that never sourced the session vars (agents, T3 Code,
    # systemd units), so pin the homedir instead of relying on $GNUPGHOME.
    programs.git.signing.signer = "${pkgs.writeShellScript "gpg-signer" ''
      export GNUPGHOME="${config.programs.gpg.homedir}"
      exec ${gpg} "$@"
    ''}";

    services.gpg-agent = {
      enable = cfg.enable;
      enableSshSupport = false;
      pinentry = {
        package = if pkgs.stdenv.hostPlatform.isDarwin then pkgs.pinentry_mac else pkgs.pinentry-rofi;
      };
    };

    sops.secrets = listToAttrs (
      map (k: nameValuePair "gpgKeys/${k}/private" { mode = "0600"; }) secretKeys
    );

    # Import secret keys from sops plus the public Gitea key, and mark my own keys
    # ultimately trusted (so Gitea's key, which my master certified, is valid too).
    # Runs after sops-nix has written the secrets (sops-nix is a user service on Linux, so a
    # home.activation step would run before the files exist).
    systemd.user.services.gpg-import-keys = {
      Unit = {
        Description = "Import my GPG keys from sops";
        After = [ "sops-nix.service" ];
        Requires = [ "sops-nix.service" ];
      };
      Service = {
        Type = "oneshot";
        RemainAfterExit = true;
        Environment = "GNUPGHOME=${config.programs.gpg.homedir}";
        ExecStart = "${pkgs.writeShellScript "gpg-import-keys" ''
          set -u
          ${concatMapStrings (k: ''
            f=${config.sops.secrets."gpgKeys/${k}/private".path}
            ${gpg} --batch --quiet --import "$f"
            for fpr in $(${gpg} --show-keys --with-colons "$f" | ${pkgs.gawk}/bin/awk -F: '/^sec/{s=1} s && /^fpr/{print $10; s=0}'); do
              echo "$fpr:6:" | ${gpg} --batch --quiet --import-ownertrust
            done
          '') secretKeys}
          ${gpg} --batch --quiet --import ${rootPath + /keys/gitea.asc}
        ''}";
      };
      Install.WantedBy = [ "default.target" ];
    };

    systemd.user.timers.gpg-expiry-check = mkIf cfg.expiryWarning.enable {
      Unit.Description = "Daily GPG expiry check";
      Timer = {
        OnCalendar = "daily";
        Persistent = true;
      };
      Install.WantedBy = [ "timers.target" ];
    };

    systemd.user.services.gpg-expiry-check = mkIf cfg.expiryWarning.enable {
      Unit.Description = "Warn before my GPG subkeys expire";
      Service = {
        Type = "oneshot";
        ExecStart = "${expiryCheck}";
      };
    };
  };
}
