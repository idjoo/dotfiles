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
  };
}
