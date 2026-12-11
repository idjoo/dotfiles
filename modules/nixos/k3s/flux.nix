# Bootstrap Secrets for Flux. The Flux Operator, its FluxInstance and every workload are
# managed by Flux itself from git.idjo.cc/idjo/infra, over Gitea's in-cluster SSH
# (clusters/ox, Flux in clusters/ox/flux-system). github.com/idjoo/infra is Gitea's push
# mirror. Only what Flux needs before it can read that repo lives here.
#
# The repo is private: Flux reads it with the read-only deploy key `flux-ox` (registered on
# both Gitea and GitHub), whose private key is stored base64-encoded in secrets/config.yaml
# under flux/deployKey.
#
# Secrets in that repo are SOPS-encrypted (see its .sops.yaml). Flux decrypts them with the
# cluster's own age key (public age1rp5qaut9v7lwrv5z3j5zwkrwr56j49unla054ntpm9qcrkeln4tsuzzzrs),
# stored in secrets/config.yaml under flux/sopsAgeKey and handed to Flux as Secret `sops-age`.
#
# Rebuilding the cluster from scratch: these Secrets alone don't install Flux. Install the
# operator and apply clusters/ox/flux-system once, e.g.
#   helm install flux-operator oci://ghcr.io/controlplaneio-fluxcd/charts/flux-operator -n flux-system
#   kubectl apply -f clusters/ox/flux-system/fluxinstance.yaml
# and Flux takes over from there. Gitea doesn't exist yet on a fresh cluster, so apply the
# FluxInstance with its sync url pointed at GitHub, then switch back once Gitea is up.
{
  lib,
  config,
  rootPath,
  ...
}:
with lib;
let
  namespace = "flux-system";
  pullSecret = "flux-system";
  sopsSecret = "sops-age";

  knownHosts = [
    # Gitea's built-in SSH server, reached in-cluster. The host keys live on Gitea's PVC;
    # if they change, rescan with `ssh-keyscan gitea-ssh.gitea.svc.cluster.local` from a pod.
    "gitea-ssh.gitea.svc.cluster.local ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMl49YtguxZTXbTmvoupXinOo6F6mEKCG1mPrR8aJ2ZI"
    "gitea-ssh.gitea.svc.cluster.local ecdsa-sha2-nistp256 AAAAE2VjZHNhLXNoYTItbmlzdHAyNTYAAAAIbmlzdHAyNTYAAABBBCkzGnk4MOUYF1M/JBAsl34XS7Ibue7r3AuakcSZoP5ilYfz+BbYGh9Hnh+GN2kYPXrp3fmV0HYZ7UWhtYkbwYU="
    # GitHub (from `gh api meta --jq .ssh_keys`), kept for the fallback: if Gitea is down,
    # point the FluxInstance sync url at ssh://git@github.com/idjoo/infra (the push mirror,
    # which still has `flux-ox` as a deploy key).
    "github.com ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOMqqnkVzrm0SdG6UOoqKLsabgH5C9okWi0dh2l9GKJl"
    "github.com ecdsa-sha2-nistp256 AAAAE2VjZHNhLXNoYTItbmlzdHAyNTYAAAAIbmlzdHAyNTYAAABBBEmKSENjQEezOmxkZMy7opKgwFB9nkt5YRrYMjNuG5N87uRgg6CLrbo5wAdT/y6v0mKV0U2w0WZ2YB/++Tpockg="
  ];
in
{
  config = mkIf (config.modules.k3s.enable && config.modules.k3s.role == "server") {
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
        ${concatMapStrings (h: "    ${h}\n") knownHosts}'';
    };

    # age key Flux uses to decrypt SOPS secrets in the repo.
    sops.secrets."flux/sopsAgeKey".sopsFile = rootPath + /secrets/config.yaml;
    sops.templates."flux-sops-age.yaml" = {
      path = "/var/lib/rancher/k3s/server/manifests/flux-sops-age.yaml";
      content = ''
        apiVersion: v1
        kind: Namespace
        metadata:
          name: ${namespace}
        ---
        apiVersion: v1
        kind: Secret
        metadata:
          name: ${sopsSecret}
          namespace: ${namespace}
        stringData:
          age.agekey: ${config.sops.placeholder."flux/sopsAgeKey"}
      '';
    };
  };
}
