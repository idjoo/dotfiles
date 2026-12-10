# Single-node k3s server. k3s's bundled Traefik is off; its ServiceLB is on and serves Traefik's
# LoadBalancer Service (Traefik itself is a Flux HelmRelease). Add-ons, one file each:
#   - flux.nix: Flux via the Flux Operator, syncing idjoo/infra → clusters/ox
#
# Datastore: kine on the OCI HeatWave MySQL `mysql-shared` (10.0.0.20, database + user `k3s`,
# TLS without verification like every other client), not the default SQLite. The endpoint,
# password included, is sops secret k3s/datastoreEndpoint, rendered into k3s's env file as
# K3S_DATASTORE_ENDPOINT. Moved off SQLite 2026-12-10 by copying the kine table row for row;
# the old /var/lib/rancher/k3s/server/db/state.db is kept but unused. Backups: HeatWave's
# daily ones (7 days). k3s can't start while HeatWave is unreachable; running pods keep going.
#
# kubectl on the host: KUBECONFIG=/etc/rancher/k3s/k3s.yaml (readable by wheel)
{
  inputs,
  pkgs,
  lib,
  config,
  rootPath,
  ...
}:
with lib;
let
  cfg = config.modules.k3s;
  hostName = config.networking.hostName;
in
{
  imports = [
    inputs.sops-nix.nixosModules.sops
    ./flux.nix
  ];

  options.modules.k3s = {
    enable = mkEnableOption "k3s";
  };

  config = mkIf cfg.enable {
    services.k3s = {
      enable = true;
      role = "server";
      # Latest k3s minor, from nixpkgs master (unstable lags a patch or two behind).
      # A minor upgrade: never skip one, and take a HeatWave backup of the k3s db first.
      package = pkgs.master.k3s_1_37;
      disable = [
        "traefik"
        # nixpkgs k3s 1.37 ships this manifest without its chart (static/charts 404s); unused here.
        "gateway-api-crd"
      ];
      extraFlags = [
        "--write-kubeconfig-mode=0640"
        "--write-kubeconfig-group=wheel"
        "--tls-san=${hostName}"
        "--tls-san=${hostName}.wyvern-vector.ts.net"
      ];
      environmentFile = config.sops.templates."k3s.env".path;
    };

    sops.secrets."k3s/datastoreEndpoint".sopsFile = rootPath + /secrets/config.yaml;
    sops.templates."k3s.env" = {
      content = ''
        K3S_DATASTORE_ENDPOINT=${config.sops.placeholder."k3s/datastoreEndpoint"}
      '';
      restartUnits = [ "k3s.service" ];
    };

    environment.systemPackages = with pkgs; [
      kubectl
      kubernetes-helm
      k9s
    ];

    environment.variables.KUBECONFIG = "/etc/rancher/k3s/k3s.yaml";
  };
}
