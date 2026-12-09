# Single-node k3s server. k3s's bundled Traefik is off; its ServiceLB is on and serves Traefik's
# LoadBalancer Service (Traefik itself is a Flux HelmRelease). Add-ons, one file each:
#   - flux.nix: Flux via the Flux Operator, syncing idjoo/infra → clusters/ox
#
# kubectl on the host: KUBECONFIG=/etc/rancher/k3s/k3s.yaml (readable by wheel)
{
  inputs,
  pkgs,
  lib,
  config,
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
      # A minor upgrade: never skip one, and take a k3s etcd/sqlite backup first.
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
    };

    environment.systemPackages = with pkgs; [
      kubectl
      kubernetes-helm
      k9s
    ];

    environment.variables.KUBECONFIG = "/etc/rancher/k3s/k3s.yaml";
  };
}
