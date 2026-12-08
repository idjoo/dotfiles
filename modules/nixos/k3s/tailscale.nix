# The cluster side of Tailscale on dragon. The Tailscale Kubernetes Operator itself (and its
# OAuth Secret) is installed by Flux from git@github.com:idjoo/infra (clusters/ox/tailscale).
{
  pkgs,
  lib,
  config,
  ...
}:
with lib;
let
  # Static endpoints for the ingress ProxyGroup (infra repo: clusters/ox/tailscale/proxyclass.yaml).
  # Its proxy pods sit behind OCI's NAT gateway like everything else, so tailnet clients would
  # only reach them through DERP (too slow for video). Each replica gets a NodePort here, the
  # node advertises the public IP of the public-IP VNIC (see ../tailscale), and OCI list
  # sl-tailscale allows these UDP ports.
  publicIp = "158.178.232.71";
  publicDev = "enp1s0";
  ingressPorts = "30641:30642";
  connmark = "0x1000000";
in
{
  config = mkIf config.modules.k3s.enable {
    # --node-external-ip would also make k3s advertise the API server at the public IP, which
    # pods can't reach (OCI NATs it 1:1; it isn't bound on the host), so pin the private one.
    services.k3s.extraFlags = [
      "--node-external-ip=${publicIp}"
      "--advertise-address=10.0.0.86"
    ];

    # Peers connect in on the NodePorts, so the proxies' replies must go back out the public
    # VNIC rather than the NAT gateway (the default route). Tag those connections and give the
    # pods' replies tailscaled's fwmark (0x80000), which ../tailscale routes via that VNIC.
    # The tag is a separate connmark bit: ../tailscale restores 0x80000 connmarks onto every
    # packet, which would also send the inbound half back out the VNIC instead of to the pod.
    systemd.services.ts-ingress-endpoints = {
      description = "Route the Tailscale ingress proxies' replies out of the public-IP VNIC";
      wantedBy = [ "multi-user.target" ];
      path = [ pkgs.iptables ];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
      };
      script = ''
        iptables -t mangle -N ts-ingress-endpoints 2>/dev/null || true
        iptables -t mangle -F ts-ingress-endpoints
        iptables -t mangle -A ts-ingress-endpoints -i ${publicDev} -p udp -m multiport --dports ${ingressPorts} \
          -j CONNMARK --set-xmark ${connmark}/${connmark}
        iptables -t mangle -A ts-ingress-endpoints -i cni0 -m connmark --mark ${connmark}/${connmark} \
          -j MARK --set-xmark 0x80000/0xff0000
        iptables -t mangle -C PREROUTING -j ts-ingress-endpoints 2>/dev/null \
          || iptables -t mangle -I PREROUTING -j ts-ingress-endpoints
      '';
      preStop = ''
        iptables -t mangle -D PREROUTING -j ts-ingress-endpoints 2>/dev/null || true
        iptables -t mangle -F ts-ingress-endpoints 2>/dev/null || true
        iptables -t mangle -X ts-ingress-endpoints 2>/dev/null || true
      '';
    };
  };
}
