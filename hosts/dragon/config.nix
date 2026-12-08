# Dragon - OCI ARM cloud VM configuration
{
  inputs,
  outputs,
  lib,
  config,
  pkgs,
  rootPath,
  modulesPath,
  ...
}:
{
  imports = [
    outputs.nixosModules
    ./disko.nix
    ./komodo.nix
    ./media-backup.nix
    (modulesPath + "/profiles/qemu-guest.nix")
  ];

  nixpkgs = {
    hostPlatform = "aarch64-linux";

    overlays = [
      outputs.overlays.additions
      outputs.overlays.modifications
      outputs.overlays.stable-packages
      outputs.overlays.master-packages
      outputs.overlays.llm-agents
    ];

    config = {
      allowUnfree = true;
    };
  };

  nix =
    let
      flakeInputs = lib.filterAttrs (_: lib.isType "flake") inputs;
    in
    {
      settings = {
        trusted-users = [ "${outputs.lib.username}" ];

        substituters = [
          "https://cache.nixos.org"
          "https://nix-community.cachix.org"
          "https://cache.numtide.com"
        ];

        trusted-public-keys = [
          "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
          "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
          "niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g="
        ];

        experimental-features = [
          "nix-command"
          "flakes"
        ];

        flake-registry = "";

        # Workaround for https://github.com/NixOS/nix/issues/9574
        nix-path = config.nix.nixPath;
      };

      channel.enable = false;

      registry = lib.mapAttrs (_: flake: { inherit flake; }) flakeInputs;
      nixPath = lib.mapAttrsToList (n: _: "${n}=flake:${n}") flakeInputs;
    };

  # Boot configuration for OCI
  boot = {
    loader = {
      systemd-boot.enable = true;
      efi.canTouchEfiVariables = true;
    };
    initrd.availableKernelModules = [
      "xhci_pci"
      "virtio_pci"
      "virtio_scsi"
      "usbhid"
    ];
    kernelModules = [ ];
    extraModulePackages = [ ];
  };

  # hostname
  networking.hostName = "dragon";

  # Enable networking (OCI handles DHCP)
  networking.useDHCP = true;
  networking.networkmanager.enable = false;

  # services
  services = {
    openssh = {
      enable = true;
      settings.X11Forwarding = true;
      # guest can't tunnel into services bound to localhost
      extraConfig = ''
        Match User guest
          AllowTcpForwarding no
          AllowStreamLocalForwarding no
          AllowAgentForwarding no
          X11Forwarding no
          PermitTunnel no
      '';
    };
  };

  virtualisation = {
    docker.enable = true;
  };

  # No host firewall: OCI's security lists and NSGs filter everything reaching the VNICs
  # (infra repo: clouds/oci). Tailnet traffic never passes them and was never filtered here
  # either (tailscaled accepts all of tailscale0 ahead of the host firewall), so the Tailscale
  # policy file decides what tailnet peers can reach.
  networking.firewall.enable = false;

  # time zone
  time.timeZone = "Asia/Jakarta";

  # locale
  i18n.defaultLocale = "en_US.UTF-8";
  i18n.extraLocaleSettings = {
    LC_ADDRESS = "en_US.UTF-8";
    LC_IDENTIFICATION = "en_US.UTF-8";
    LC_MEASUREMENT = "en_US.UTF-8";
    LC_MONETARY = "en_US.UTF-8";
    LC_NAME = "en_US.UTF-8";
    LC_NUMERIC = "en_US.UTF-8";
    LC_PAPER = "en_US.UTF-8";
    LC_TELEPHONE = "en_US.UTF-8";
    LC_TIME = "en_US.UTF-8";
  };

  # user accounts
  users.users.${outputs.lib.username} = {
    isNormalUser = true;
    description = "Adrianus Vian Habirowo";
    extraGroups = [
      "wheel"
      "docker"
    ];
    packages = [ ];
    shell = pkgs.zsh;
    useDefaultShell = true;
    homeMode = "700";
    # keep user services (e.g. t3code) running without a login session
    linger = true;
    # SSH authorized keys (public keys are not secret, can be hardcoded)
    # These correspond to the private keys managed by sops
    openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOWyabW5NL2Ul6e1/FIn/nbx+Dl1GlpBOtNDRhba6YLd vian@idjo.cc"
    ];
  };

  # Unprivileged guest account for friends: no wheel/docker, can't read other homes.
  # Private key lives in sops at sshKeys/guest/id_ed25519.
  users.users.guest = {
    isNormalUser = true;
    uid = 1001;
    description = "Guest";
    extraGroups = [ ];
    shell = pkgs.zsh;
    openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAINewv64MowdT7RBLOF+do/ooWjKabHOVuRvG7jJqyqYt guest@dragon"
    ];
  };

  # Cap guest resources so they can't starve the host
  systemd.slices."user-1001" = {
    overrideStrategy = "asDropin";
    sliceConfig = {
      CPUQuota = "200%";
      MemoryMax = "4G";
      TasksMax = 512;
    };
  };

  # Allow root login for nixos-anywhere initial deployment
  users.users.root.openssh.authorizedKeys.keys = [
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOWyabW5NL2Ul6e1/FIn/nbx+Dl1GlpBOtNDRhba6YLd vian@idjo.cc"
  ];

  programs = {
    zsh.enable = true;
  };

  modules = {
    comma.enable = true;
    k3s.enable = true;
    stylix.enable = true;
    tailscale.enable = true;
    utils = {
      enable = true;
      gui.enable = false;
    };
  };

  system.stateVersion = "23.11";
}
