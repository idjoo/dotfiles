# The Tailscale Kubernetes Operator, which exposes services on the tailnet instead of
# Traefik/ServiceLB:
#   - Service  `type: LoadBalancer` + `loadBalancerClass: tailscale` → tailnet device
#   - Ingress  `ingressClassName: tailscale` → https://<name>.wyvern-vector.ts.net
#   - Service annotation `tailscale.com/expose: "true"` also works
#   - Public internet via Funnel: add `tailscale.com/funnel: "true"` to a tailscale Ingress
#     (tag:k8s has the funnel nodeAttr; served on 443 at https://<name>.wyvern-vector.ts.net)
#
# kubectl from the tailnet, authenticated by Tailscale identity via the operator's
# API server proxy: `tailscale configure kubeconfig ox`
#
# Tailscale admin prerequisites (see the tailscale-operator docs):
#   - tagOwners for tag:k8s-operator (owned by you) and tag:k8s (owned by tag:k8s-operator)
#   - OAuth client with tag:k8s-operator and scopes Devices Core + Auth Keys + Services (write);
#     its id/secret live in secrets/config.yaml under tailscale/operator/{clientId,clientSecret}
#   - for Ingresses on the ProxyGroup: tag:server owned by tag:k8s-operator, and
#     autoApprovers.services allowing tag:k8s to host tag:server Services
#   - a grant giving you `tailscale.com/cap/kubernetes` impersonation of system:masters
#     on tag:k8s-operator, for the API server proxy
#   - nodeAttrs `{"target": ["tag:k8s"], "attr": ["funnel"]}` so operator proxies can use Funnel
{
  lib,
  config,
  rootPath,
  ...
}:
with lib;
let
  # Tailnet devices are named after Chinese zodiac animals (dog, dragon, ...).
  # The ox is the tireless beast of burden, hauling the cluster's workloads.
  operatorHostname = "ox";

  # Static endpoints for the ingress ProxyGroup (infra repo: clusters/ox/tailscale/proxyclass.yaml).
  # Its proxy pods sit behind OCI's NAT gateway like everything else, so tailnet clients would
  # only reach them through DERP (too slow for video). Each replica gets a NodePort here, the
  # node advertises the public IP of the public-IP VNIC (see ../tailscale), and OCI list
  # sl-tailscale allows these UDP ports.
  publicIp = "158.178.232.71";
  publicDev = "enp1s0";
  ingressPorts = "30641:30642";
  proxyPort = "13194"; # kubectl -n tailscale get svc ingress-0-nodeport -o jsonpath='{.spec.ports[0].targetPort}'
  connmark = "0x1000000";
in
{
  config = mkIf config.modules.k3s.enable {
    services.k3s.autoDeployCharts.tailscale-operator = {
      repo = "https://pkgs.tailscale.com/helmcharts";
      name = "tailscale-operator";
      version = "1.106.4";
      hash = "sha256-QnOUl16xCxQ5jbDikw0cACTXDKgPsyaiqRq0MWcDB0o=";
      targetNamespace = "tailscale";
      createNamespace = true;
      values = {
        # OAuth creds come from the operator-oauth Secret below, not chart values
        operatorConfig.hostname = operatorHostname;
        apiServerProxyConfig.mode = "true";
      };
    };

    # The chart mounts Secret tailscale/operator-oauth when no oauth values are set.
    # Rendered by sops-nix straight into k3s's auto-deploy manifests directory.
    sops.secrets = {
      "tailscale/operator/clientId".sopsFile = rootPath + /secrets/config.yaml;
      "tailscale/operator/clientSecret".sopsFile = rootPath + /secrets/config.yaml;
    };
    sops.templates."tailscale-operator-oauth.yaml" = {
      path = "/var/lib/rancher/k3s/server/manifests/tailscale-operator-oauth.yaml";
      content = ''
        apiVersion: v1
        kind: Namespace
        metadata:
          name: tailscale
        ---
        apiVersion: v1
        kind: Secret
        metadata:
          name: operator-oauth
          namespace: tailscale
        stringData:
          client_id: ${config.sops.placeholder."tailscale/operator/clientId"}
          client_secret: ${config.sops.placeholder."tailscale/operator/clientSecret"}
      '';
    };

    # --node-external-ip would also make k3s advertise the API server at the public IP, which
    # pods can't reach (OCI NATs it 1:1; it isn't bound on the host), so pin the private one.
    services.k3s.extraFlags = [
      "--node-external-ip=${publicIp}"
      "--advertise-address=10.0.0.86"
    ];

    # The proxies' WireGuard traffic must use the public VNIC, both ways. Packets from the pods
    # get tailscaled's fwmark (0x80000), which ../tailscale routes via that VNIC:
    #   - replies on connections that came in on the NodePorts. These are tagged with their own
    #     connmark bit, because ../tailscale restores 0x80000 connmarks onto every packet, which
    #     would also send the inbound half back out the VNIC instead of to the pod.
    #   - packets the proxies start themselves, from their tailscaled port (the NodePort
    #     Services' targetPort, which the operator picked at random and keeps). Otherwise they
    #     leave via the NAT gateway, whose hard NAT stops hole punching.
    networking.firewall.extraCommands = ''
      iptables -t mangle -N ts-ingress-endpoints 2>/dev/null || true
      iptables -t mangle -F ts-ingress-endpoints
      iptables -t mangle -A ts-ingress-endpoints -i ${publicDev} -p udp -m multiport --dports ${ingressPorts} \
        -j CONNMARK --set-xmark ${connmark}/${connmark}
      iptables -t mangle -A ts-ingress-endpoints -i cni0 -m connmark --mark ${connmark}/${connmark} \
        -j MARK --set-xmark 0x80000/0xff0000
      iptables -t mangle -A ts-ingress-endpoints -i cni0 -s 10.42.0.0/16 -p udp --sport ${proxyPort} \
        -j MARK --set-xmark 0x80000/0xff0000
      iptables -t mangle -C PREROUTING -j ts-ingress-endpoints 2>/dev/null \
        || iptables -t mangle -I PREROUTING -j ts-ingress-endpoints
    '';
    networking.firewall.extraStopCommands = ''
      iptables -t mangle -D PREROUTING -j ts-ingress-endpoints 2>/dev/null || true
      iptables -t mangle -F ts-ingress-endpoints 2>/dev/null || true
      iptables -t mangle -X ts-ingress-endpoints 2>/dev/null || true
    '';
  };
}
