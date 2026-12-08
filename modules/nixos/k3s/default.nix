# Single-node k3s server. Add-ons are k3s auto-deploy Helm charts, one file each:
#   - tailscale.nix: Tailscale Kubernetes Operator (tailnet ingress + API server proxy);
#     k3s's bundled Traefik and ServiceLB are off
#   - public-ingress.nix: return routing for the public load balancer in front of Traefik
#     (Traefik itself is a Flux HelmRelease)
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
    ./tailscale.nix
    ./flux.nix
    ./public-ingress.nix
  ];

  options.modules.k3s = {
    enable = mkEnableOption "k3s";
  };

  config = mkIf cfg.enable {
    services.k3s = {
      enable = true;
      role = "server";
      disable = [
        "traefik"
        "servicelb"
      ];
      extraFlags = [
        "--write-kubeconfig-mode=0640"
        "--write-kubeconfig-group=wheel"
        "--tls-san=${hostName}"
        "--tls-san=${hostName}.wyvern-vector.ts.net"
      ];
    };

    networking.firewall = {
      interfaces.tailscale0.allowedTCPPorts = [ 6443 ];
      # pod/service traffic to the host (CoreDNS, metrics-server → kubelet)
      trustedInterfaces = [
        "cni0"
        "flannel.1"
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
