# Public ingress: the OCI Network Load Balancer nlb-public (infra repo: clouds/oci/loadbalancer.tf)
# forwards 80/443/22 to Traefik on dragon's primary VNIC, at ports 8080/8443/2222 that k3s's
# ServiceLB binds for Traefik's LoadBalancer Service (infra repo: clusters/ox/traefik). They
# avoid 22 (sshd) and 443 (tailscale serve), which ServiceLB would take over on every address.
#
# The NLB itself sits in subnet-public (10.0.1.0/24), which is directly connected on the public
# VNIC, so replies to its health checks would leave that VNIC instead of the one they came in
# on, and OCI drops them. Tag connections to those ports and send the pods' replies back out
# the primary VNIC. Client replies (source IPs are preserved) take that path anyway.
{
  pkgs,
  lib,
  config,
  ...
}:
with lib;
let
  dev = "enp0s6";
  gateway = "10.0.0.1";
  # Traefik http/https/ssh (ssh is Gitea). 30080/30443/30022 are the old NodePorts, kept until
  # the NLB has moved over.
  ports = "8080,8443,2222,30080,30443,30022";
  # A connmark/fwmark bit of its own: ../tailscale owns 0xff0000, ./tailscale.nix 0x1000000.
  mark = "0x2000000";
  table = "201";
  priority = "5100";
in
{
  config = mkIf config.modules.k3s.enable {
    systemd.services.nlb-ingress = {
      description = "Route replies to the public load balancer out of the primary VNIC";
      wantedBy = [ "multi-user.target" ];
      after = [ "network-online.target" ];
      wants = [ "network-online.target" ];
      path = [
        pkgs.iproute2
        pkgs.iptables
      ];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
      };
      script = ''
        iptables -t mangle -N nlb-ingress 2>/dev/null || true
        iptables -t mangle -F nlb-ingress
        iptables -t mangle -A nlb-ingress -i ${dev} -p tcp -m multiport --dports ${ports} \
          -j CONNMARK --set-xmark ${mark}/${mark}
        iptables -t mangle -A nlb-ingress -i cni0 -m connmark --mark ${mark}/${mark} \
          -j MARK --set-xmark ${mark}/${mark}
        iptables -t mangle -C PREROUTING -j nlb-ingress 2>/dev/null \
          || iptables -t mangle -I PREROUTING -j nlb-ingress

        ip route replace default via ${gateway} dev ${dev} table ${table}
        ip rule del priority ${priority} 2>/dev/null || true
        ip rule add priority ${priority} fwmark ${mark}/${mark} lookup ${table}
      '';
      preStop = ''
        ip rule del priority ${priority} || true
        ip route flush table ${table} || true
        iptables -t mangle -D PREROUTING -j nlb-ingress 2>/dev/null || true
        iptables -t mangle -F nlb-ingress 2>/dev/null || true
        iptables -t mangle -X nlb-ingress 2>/dev/null || true
      '';
    };
  };
}
