# dragon-tail: first worker node of the ox k3s cluster (server: dragon). A Sumopod VPS
# (Tencent Cloud underneath; 2 vCPU, 2 GB, 40 GB, 20 Mbps / 512 GB a month), ~16 ms from
# dragon. Public IP 43.173.33.8 (1:1 NAT onto eth0 10.11.44.116), so unlike dragon it can take
# direct Tailscale connections.
#
# Joins the cluster over Tailscale as a k3s agent (modules/nixos/k3s). Installed with
# nixos-anywhere; its sops key is the SSH host key, so it can only read secrets/dragon-tail.yaml.
{
  inputs,
  outputs,
  lib,
  pkgs,
  rootPath,
  modulesPath,
  ...
}:
{
  imports = [
    outputs.nixosModules
    ./disko.nix
    (modulesPath + "/profiles/qemu-guest.nix")
  ];

  nixpkgs = {
    hostPlatform = "x86_64-linux";
    overlays = [
      outputs.overlays.additions
      outputs.overlays.modifications
      outputs.overlays.stable-packages
      outputs.overlays.master-packages
    ];
    config.allowUnfree = true;
  };

  nix.settings = {
    trusted-users = [ "${outputs.lib.username}" ];
    experimental-features = [
      "nix-command"
      "flakes"
    ];
  };
  nix.gc = {
    automatic = true;
    options = "--delete-older-than 7d";
  };

  boot.loader.grub = {
    enable = true;
    efiSupport = true;
    efiInstallAsRemovable = true;
  };
  boot.initrd.availableKernelModules = [
    "virtio_pci"
    "virtio_blk"
    "virtio_scsi"
    "ata_piix"
    "uhci_hcd"
  ];

  networking.hostName = "dragon-tail";
  networking.useDHCP = true;

  # 2 GB RAM: compressed swap in RAM keeps the agent and its pods from OOMing on spikes.
  zramSwap.enable = true;

  # Unlike dragon this box sits on the internet unfiltered: only SSH and Tailscale's UDP port
  # are open. Everything else (kubelet, VXLAN, pods) is reached over tailscale0.
  networking.firewall = {
    enable = true;
    allowedTCPPorts = [ 22 ];
    allowedUDPPorts = [ 41641 ];
    trustedInterfaces = [
      "tailscale0"
      "cni0"
      "flannel.1"
    ];
    # Pod traffic and Tailscale subnet routes fail strict reverse-path checks.
    checkReversePath = "loose";
  };

  sops = {
    defaultSopsFile = rootPath + /secrets/dragon-tail.yaml;
    age.sshKeyPaths = [ "/etc/ssh/ssh_host_ed25519_key" ];
  };

  time.timeZone = "Asia/Jakarta";
  i18n.defaultLocale = "en_US.UTF-8";

  users.users.${outputs.lib.username} = {
    isNormalUser = true;
    extraGroups = [ "wheel" ];
    # SSH authorized keys come from keys.nix via modules.ssh.
  };
  # No password on this box: wheel uses sudo through SSH keys only.
  security.sudo.wheelNeedsPassword = false;
  users.users.root.openssh.authorizedKeys.keys = (import (rootPath + /keys.nix)).authorizedKeys;

  environment.systemPackages = with pkgs; [
    git
    htop
    vim
  ];

  modules = {
    k3s = {
      enable = true;
      role = "agent";
    };
    ssh = {
      enable = true;
      askPassword = false;
    };
    tailscale = {
      enable = true;
      useExitNode = false;
      # Public 1:1 IP, so it relays for peers that would otherwise use DERP Singapore.
      relayServerPort = 40000;
    };
  };

  system.stateVersion = "25.11";
}
