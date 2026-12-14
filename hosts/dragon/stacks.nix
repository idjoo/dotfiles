# Persistent host paths shared by ox and standalone Docker Compose projects.
{
  inputs,
  lib,
  rootPath,
  ...
}:
let
  user = "idjo";
  stacksDir = "/var/lib/stacks";
  stackSecrets = [ "whatsapp-vian" "media" "homepage" "tracearr" ];
in
{
  imports = [ inputs.sops-nix.nixosModules.sops ];

  sops = {
    age.keyFile = "/home/${user}/.config/sops/age/keys.txt";
    age.sshKeyPaths = [ ];
    gnupg.sshKeyPaths = [ ];

    secrets = lib.genAttrs (map (n: "stacks/${n}.env") stackSecrets) (name: {
      sopsFile = rootPath + "/secrets/${name}";
      format = "dotenv";
      key = "";
      path = "${stacksDir}/secrets/${lib.removePrefix "stacks/" name}";
    });
  };

  systemd.tmpfiles.rules = [
    "d ${stacksDir} 0755 root root -"
    "d ${stacksDir}/secrets 0750 root root -"
    # app state (owned by the uid each container runs as)
    "d ${stacksDir}/waha 0755 root root -"
    "d ${stacksDir}/whatsapp-vian 0755 ${user} users -"
    "d ${stacksDir}/bolak-balok 0755 ${user} users -"
    "d ${stacksDir}/survivor-picker 0755 ${user} users -"
    # artex (now on the ox k3s cluster, hostPath) runs as root; data/ holds dirs owned by its
    # executor uid 10001
    "d ${stacksDir}/artex 0755 root root -"
    # cliproxyapi + hub (now on the ox k3s cluster, hostPath) run as idjo; proxy/ holds config.yaml + OAuth tokens, so keep it private
    "d ${stacksDir}/cliproxyapi 0755 ${user} users -"
    "d ${stacksDir}/cliproxyapi/proxy 0700 ${user} users -"
    "d ${stacksDir}/cliproxyapi/hub 0755 ${user} users -"
    # media (*arrs, Jellyfin, Decypharr, Seerr) runs as idjo (LSIO PUID/PGID or user: 1000:100).
    # mnt/ is Decypharr's rclone mount of Real-Debrid; library/ holds symlinks into it.
    "d ${stacksDir}/media 0755 ${user} users -"
    "d ${stacksDir}/media/config 0755 ${user} users -"
    # apps that run as user: 1000:100 can't create their own dir (LSIO/Decypharr chown theirs)
    "d ${stacksDir}/media/config/seerr 0755 ${user} users -"
    "d ${stacksDir}/media/config/recyclarr 0755 ${user} users -"
    "d ${stacksDir}/media/mnt 0755 ${user} users -"
    # Decypharr's "download folder": symlinks the *arrs import (rename) into library/
    "d ${stacksDir}/media/downloads 0755 ${user} users -"
    "d ${stacksDir}/media/downloads/sonarr 0755 ${user} users -"
    "d ${stacksDir}/media/downloads/radarr 0755 ${user} users -"
    "d ${stacksDir}/media/library 0755 ${user} users -"
    "d ${stacksDir}/media/library/movies 0755 ${user} users -"
    "d ${stacksDir}/media/library/tv 0755 ${user} users -"
    "d ${stacksDir}/media/library/anime 0755 ${user} users -"
    "d ${stacksDir}/media/library/kdrama 0755 ${user} users -"
    "d ${stacksDir}/media/library/cdrama 0755 ${user} users -"
    # music is real files (Lidarr + qBittorrent over Mullvad), not debrid symlinks
    "d ${stacksDir}/media/library/music 0755 ${user} users -"
    "d ${stacksDir}/media/downloads/torrents 0755 ${user} users -"
    # Tailscale state of qBittorrent's VPN node (dragon-torrent); kept out of config/ (Drive backup)
    "d ${stacksDir}/media/vpn 0700 ${user} users -"
  ];
}
