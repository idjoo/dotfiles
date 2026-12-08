# Flux, installed and managed by the Flux Operator (no `flux bootstrap`).
#
#   - flux-operator chart: the operator and the FluxInstance CRD
#   - flux-instance chart: a FluxInstance that installs the Flux controllers and syncs
#     git@github.com:idjoo/infra (master) → clusters/ox
#
# Cluster workloads live in that repo as plain YAML (HelmRelease + chart sources).
# Upgrading Flux means bumping `fluxVersion` or the chart versions below.
#
# The repo is private: Flux reads it with the read-only deploy key `flux-ox`, whose private
# key is stored base64-encoded in secrets/config.yaml under flux/deployKey.
{
  lib,
  config,
  rootPath,
  ...
}:
with lib;
let
  chartVersion = "0.64.1";
  fluxVersion = "2.10.x";
  namespace = "flux-system";
  pullSecret = "flux-system";

  # From `gh api meta --jq .ssh_keys`
  githubKnownHosts = [
    "github.com ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOMqqnkVzrm0SdG6UOoqKLsabgH5C9okWi0dh2l9GKJl"
    "github.com ecdsa-sha2-nistp256 AAAAE2VjZHNhLXNoYTItbmlzdHAyNTYAAAAIbmlzdHAyNTYAAABBBEmKSENjQEezOmxkZMy7opKgwFB9nkt5YRrYMjNuG5N87uRgg6CLrbo5wAdT/y6v0mKV0U2w0WZ2YB/++Tpockg="
  ];
in
{
  config = mkIf config.modules.k3s.enable {
    services.k3s.autoDeployCharts = {
      flux-operator = {
        repo = "oci://ghcr.io/controlplaneio-fluxcd/charts/flux-operator";
        version = chartVersion;
        hash = "sha256-HARm8U7WMEG1UV0mOvhKMzIivfezR3VzSaEYxIVbsDQ=";
        targetNamespace = namespace;
        createNamespace = true;
      };

      # Needs the FluxInstance CRD from flux-operator; k3s's helm job retries until it exists.
      flux-instance = {
        repo = "oci://ghcr.io/controlplaneio-fluxcd/charts/flux-instance";
        version = chartVersion;
        hash = "sha256-SG9iJ9Y2z/a77+zymM9g+nPcTZAbBA82UdY0pqKRME0=";
        targetNamespace = namespace;
        createNamespace = true;
        values.instance = {
          distribution.version = fluxVersion;
          components = [
            "source-controller"
            "kustomize-controller"
            "helm-controller"
            "notification-controller"
          ];
          sync = {
            kind = "GitRepository";
            url = "ssh://git@github.com/idjoo/infra";
            ref = "refs/heads/master";
            path = "clusters/ox";
            inherit pullSecret;
          };
        };
      };
    };

    # Git SSH credentials for the sync, rendered by sops-nix into k3s's auto-deploy manifests.
    sops.secrets."flux/deployKey".sopsFile = rootPath + /secrets/config.yaml;
    sops.templates."flux-deploy-key.yaml" = {
      path = "/var/lib/rancher/k3s/server/manifests/flux-deploy-key.yaml";
      content = ''
        apiVersion: v1
        kind: Namespace
        metadata:
          name: ${namespace}
        ---
        apiVersion: v1
        kind: Secret
        metadata:
          name: ${pullSecret}
          namespace: ${namespace}
        data:
          identity: ${config.sops.placeholder."flux/deployKey"}
        stringData:
          known_hosts: |
        ${concatMapStrings (h: "    ${h}\n") githubKnownHosts}'';
    };
  };
}
