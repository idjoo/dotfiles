# Nightly off-host copy of the media stack's app configs (*arr DBs + their own zip backups,
# Jellyfin users/watch state, Seerr, Decypharr, Recyclarr) to Google Drive.
#
#   source: /var/lib/stacks/media/config
#   dest:   gdrive:dragon-backups/media/current   (mirror)
#           gdrive:dragon-backups/media/old/<date> (files changed/deleted by that run, kept 30 days)
#
# The rclone remote lives in secrets/rclone-gdrive.conf (sops, one [gdrive] section). It is
# copied to a writable state dir on each run so rclone can persist refreshed OAuth tokens.
{ config, pkgs, rootPath, ... }:
let
  src = "/var/lib/stacks/media/config";
  dest = "gdrive:dragon-backups/media";
  state = "/var/lib/media-backup";
in
{
  sops.secrets."rclone-gdrive.conf" = {
    sopsFile = rootPath + /secrets/rclone-gdrive.conf;
    format = "binary";
  };

  systemd.services.media-backup = {
    description = "Copy media stack configs to Google Drive";
    after = [ "network-online.target" ];
    wants = [ "network-online.target" ];
    serviceConfig = {
      Type = "oneshot";
      StateDirectory = "media-backup";
      Nice = 10;
      IOSchedulingClass = "idle";
    };
    path = [ pkgs.rclone pkgs.coreutils ];
    script = ''
      conf=${state}/rclone.conf
      secret=${config.sops.secrets."rclone-gdrive.conf".path}
      # keep rclone's own copy (it rewrites the refreshed token); re-seed when the secret changes
      if [ ! -s "$conf" ] || [ "$(readlink -f "$secret")" -nt "$conf" ]; then
        install -m 600 "$secret" "$conf"
      fi
      day=$(date +%F)
      rclone --config "$conf" sync ${src} ${dest}/current \
        --backup-dir ${dest}/old/$day \
        --exclude 'jellyfin/cache/**' \
        --exclude 'jellyfin/data/transcodes/**' \
        --exclude 'jellyfin/data/metadata/**' \
        --exclude 'jellyfin/log/**' \
        --exclude '*/MediaCover/**' \
        --exclude '*/logs/**' \
        --exclude '*/log/**' \
        --exclude '*.log' \
        --exclude 'decypharr/cache/**' \
        --exclude '*.db-wal' --exclude '*.db-shm' \
        --stats-one-line -v
      rclone --config "$conf" delete ${dest}/old --min-age 30d --rmdirs -v
    '';
  };

  systemd.timers.media-backup = {
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnCalendar = "*-*-* 03:30:00";
      RandomizedDelaySec = "15m";
      Persistent = true;
    };
  };
}
