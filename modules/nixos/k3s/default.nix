# k3s for the ox cluster. dragon is the only server; workers (named dragon-<attribute>, e.g.
# dragon-tail) join it as agents over Tailscale, since dragon has no public IP and sits behind
# OCI's NAT. Flannel's VXLAN therefore runs between Tailscale IPs: the server advertises its
# Tailscale IP as its external IP (--flannel-external-ip makes flannel use it), and agents use
# tailscale0 as their flannel interface, which also makes their node IP their Tailscale IP.
# Pods on agents get MTU 1230 (tailscale0's 1280 minus VXLAN).
#
# Server: k3s's bundled Traefik is off; its ServiceLB is on and serves Traefik's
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
# Agent: joins with the server's agent token (sops k3s/agentToken in the host's own secrets
# file, from dragon's /var/lib/rancher/k3s/server/agent-token).
#
# kubectl on the server: KUBECONFIG=/etc/rancher/k3s/k3s.yaml (readable by wheel)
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
  dragonTailscaleIp = "100.66.23.1";
in
{
  imports = [
    inputs.sops-nix.nixosModules.sops
    ./flux.nix
  ];

  options.modules.k3s = {
    enable = mkEnableOption "k3s";
    role = mkOption {
      type = types.enum [
        "server"
        "agent"
      ];
      default = "server";
    };
  };

  config = mkIf cfg.enable (mkMerge [
    {
      services.k3s = {
        enable = true;
        inherit (cfg) role;
        # Latest k3s minor, from nixpkgs master (unstable lags a patch or two behind).
        # A minor upgrade: never skip one, take a HeatWave backup of the k3s db first, and
        # upgrade dragon before the agents (an agent must never be newer than the server).
        package = pkgs.master.k3s_1_37;
        # Drop unused images sooner than kubelet's 85%/80% default: dragon's disk is also
        # its dev workspace and fills up.
        extraFlags = [
          "--kubelet-arg=image-gc-high-threshold=75"
          "--kubelet-arg=image-gc-low-threshold=65"
        ];
      };

      # VXLAN over tailscale0 (a TUN device) breaks with TX checksum offload: ICMP crosses
      # nodes but TCP/UDP arrive with bad checksums and are dropped.
      services.udev.extraRules = ''
        ACTION=="add", SUBSYSTEM=="net", KERNEL=="flannel.1", RUN+="${pkgs.ethtool}/bin/ethtool -K flannel.1 tx-checksum-ip-generic off"
      '';
    }

    (mkIf (cfg.role == "server") {
      services.k3s = {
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
          "--tls-san=${dragonTailscaleIp}"
          # Agents reach dragon, and its pods' VXLAN, only through Tailscale.
          "--node-external-ip=${dragonTailscaleIp}"
          "--flannel-external-ip"
          # ServiceLB (Traefik on 80/443/2222) only on dragon, which the NLB targets. Its DNAT skips
          # the host firewall, so on a worker it would publish Traefik on the worker's public IP.
          "--node-label=svccontroller.k3s.cattle.io/enablelb=true"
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

      # dragon's flannel.1 sits on enp0s6, so its VXLAN leaves with source 10.0.0.86; routed
      # into tailscale0, peers drop it because it isn't dragon's Tailscale IP. Rewrite it.
      systemd.services.k3s-vxlan-snat =
        let
          iptables = "${pkgs.iptables}/bin/iptables";
          rule = "POSTROUTING -o tailscale0 -p udp --dport 8472 -j SNAT --to-source ${dragonTailscaleIp}";
        in
        {
          description = "SNAT flannel VXLAN into Tailscale";
          wantedBy = [ "multi-user.target" ];
          after = [
            "network.target"
            "k3s.service"
            "tailscaled.service"
          ];
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
            ExecStart = "${pkgs.bash}/bin/bash -c '${iptables} -t nat -C ${rule} 2>/dev/null || ${iptables} -t nat -I ${rule}'";
            ExecStop = "${iptables} -t nat -D ${rule}";
          };
        };
    })

    (mkIf (cfg.role == "agent") {
      services.k3s = {
        serverAddr = "https://${dragonTailscaleIp}:6443";
        tokenFile = config.sops.secrets."k3s/agentToken".path;
        extraFlags = [
          "--flannel-iface=tailscale0"
          # Opt-in only: workloads need a toleration to run on workers, so nothing with a
          # hostPath or other dragon-only state lands here by accident.
          "--node-taint=dragon.idjo.cc/worker=true:NoSchedule"
        ];
      };

      sops.secrets."k3s/agentToken".restartUnits = [ "k3s.service" ];

      # The node IP comes from tailscale0: wait until it has its 100.x address.
      systemd.services.k3s = {
        after = [ "tailscaled.service" ];
        wants = [ "tailscaled.service" ];
        preStart = ''
          until ${pkgs.iproute2}/bin/ip -4 -o addr show dev tailscale0 2>/dev/null | grep -q ' 100\.'; do
            sleep 2
          done
        '';
      };
    })
  ]);
}
