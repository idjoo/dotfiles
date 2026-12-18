{
  inputs,
  outputs,
  pkgs,
  config,
  lib,
  rootPath,
  ...
}:
{
  imports = [
    outputs.nixosModules

    ./hardware.nix
    ./disko.nix
  ];

  nixpkgs = {
    overlays = [
      outputs.overlays.additions
      outputs.overlays.modifications
      outputs.overlays.stable-packages
      outputs.overlays.llm-agents

      inputs.nur.overlays.default
    ];

    config = {
      allowUnfreePredicate = (pkg: true);
    };
  };

  # bootloader
  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;

  # hibernation: resume the previous session instead of cold-booting after
  # the battery dies. Requires swap >= RAM (15 GiB here) and, because the
  # swap is a file on ext4 root, an explicit resume_offset kernel param.
  #
  # First rebuild creates /var/lib/swapfile. Then run:
  #   sudo filefrag -v /var/lib/swapfile \
  #     | awk '$1=="0:" {sub(/\.\..*/,"",$4); print $4; exit}'
  # and replace PLACEHOLDER below with the printed number, then rebuild again.
  swapDevices = [
    {
      device = "/var/lib/swapfile";
      size = 16 * 1024; # MiB, matches RAM
    }
  ];
  boot.resumeDevice = "/dev/disk/by-uuid/bfe5b52b-c15c-4365-86c6-925c053f3244";
  # If the swapfile is ever recreated (resized, moved, or after disk repair),
  # re-measure with:
  #   sudo filefrag -v /var/lib/swapfile \
  #     | awk '$1=="0:" {sub(/\.\..*/,"",$4); print $4; exit}'
  boot.kernelParams = [ "resume_offset=33488896" ];

  # hostname
  networking.hostName = "dog";

  # proxy
  # networking.proxy.default = "http://user:password@proxy:port/";
  # networking.proxy.noProxy = "127.0.0.1,localhost,internal.domain";

  # networking
  networking.networkmanager.enable = true;

  # services
  services = {
    openssh.enable = true;

    # touchpad: libinput defaults to the "adaptive" accel profile, whose
    # velocity-dependent curve makes the cursor feel slow on small movements
    # and fast on flicks. Switch to the "flat" profile so finger->cursor
    # mapping is linear (consistent sensitivity), then set a constant fast
    # speed. accelSpeed ranges -1.0 (slowest) .. 1.0 (fastest).
    #
    # NOTE: this only matches the multitouch node (ELAN067B "Touchpad",
    # PROP=5); the chip's second, relative-pointer node is pinned to the
    # same curve via xserver.inputClassSections below.
    libinput = {
      enable = true;
      touchpad = {
        accelProfile = "flat";
        accelSpeed = "1.0";
        # libinput caps accelSpeed at 1.0, which still was not enough reach
        # on this 109x54mm pad. TransformationMatrix scales the deltas after
        # acceleration and is uncapped, so it supplies the rest.
        additionalOptions = ''
          Option "TransformationMatrix" "1.5 0 0 0 1.5 0 0 0 1"
        '';
      };
    };

    # The same ELAN chip also exposes a relative-pointer node (ELAN067B
    # "Mouse", event7, PROP=0). libinput classifies it as a generic pointer,
    # so the touchpad block above does not match it and it would inherit the
    # mouse defaults (adaptive / 0.0). If the pad ever drops to HID mouse
    # mode that node drives the cursor and the feel changes mid-session. Pin
    # it to the same flat curve so the touchpad is flat no matter which node
    # is emitting.
    #
    # mkAfter is load-bearing: xorg applies every matching InputClass in file
    # order with later sections overriding earlier ones, and the generated
    # "libinput mouse configuration" section (AccelProfile "adaptive") is
    # itself an element of this very list.
    xserver.inputClassSections = lib.mkAfter [
      ''
        Identifier "ELAN touchpad mouse-node flat accel"
        MatchDriver "libinput"
        MatchProduct "ELAN067B:00 04F3:31F8 Mouse"
        Option "AccelProfile" "flat"
        Option "AccelSpeed" "1.0"
        Option "TransformationMatrix" "1.5 0 0 0 1.5 0 0 0 1"
      ''
    ];
  };

  # firewall
  networking.firewall = {
    enable = false;
    # allowedTCPPorts = [ ... ];
    # allowedUDPPorts = [ ... ];
  };

  # timezone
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

  # x11
  services.xserver = {
    enable = true;

    autorun = false;
    autoRepeatDelay = 200;
    autoRepeatInterval = 50;

    #desktopManager.xterm.enable = true;
    #displayManager.startx.enable = true;
    windowManager.herbstluftwm.enable = true;

    displayManager.sessionCommands = ''
      ${pkgs.xset}/bin/xset s off
      ${pkgs.xset}/bin/xset -dpms
      ${pkgs.xset}/bin/xset s noblank
    '';

    serverFlagsSection = ''
      Option "BlankTime" "0"
      Option "StandbyTime" "0"
      Option "SuspendTime" "0"
      Option "OffTime" "0"
    '';
  };

  services.displayManager = {
    ly = {
      enable = true;
      x11Support = true;
    };
  };

  # Secret Service for Electron safeStorage (t3code-desktop etc.), unlocked
  # with the login password through ly's PAM stack.
  services.gnome.gnome-keyring.enable = true;
  security.pam.services.ly.enableGnomeKeyring = true;

  services.logind.settings.Login = {
    # On AC: ignore the lid. On battery: suspend, then hibernate after the
    # delay set in systemd.sleep.extraConfig below.
    HandleLidSwitch = "suspend-then-hibernate";
    HandleLidSwitchExternalPower = "ignore";
    IdleAction = "ignore";
  };

  # Suspend-then-hibernate timing: stay suspended (s2idle on this hardware)
  # for HibernateDelaySec, then transition to hibernate. 10m chosen because
  # s2idle drains faster than ACPI S3 and S3 isn't available here.
  # NOTE: setting HibernateDelaySec disables systemd's automatic low-battery
  # hibernation estimate; UPower's criticalPowerAction below covers the
  # awake-with-low-battery case instead.
  systemd.sleep.settings.Sleep = {
    HibernateDelaySec = "10m";
    SuspendState = "mem";
  };

  # When battery hits the action threshold while the system is awake,
  # hibernate directly so the next boot resumes the previous session.
  services.upower = {
    enable = true;
    criticalPowerAction = "Hibernate";
    percentageLow = 15;
    percentageCritical = 7;
    percentageAction = 5;
    usePercentageForPolicy = true;
  };

  # user accounts
  users.users.${outputs.lib.username} = {
    isNormalUser = true;
    description = "Adrianus Vian Habirowo";
    extraGroups = [
      "networkmanager"
      "wheel"
      "docker"
      "video"
      "adbusers"
      "kvm"
      # lets gamemoded apply its renice/ioprio tuning to this session; the
      # group is created by programs.gamemode but starts out empty
      "gamemode"
      # raw access to optical drives (/dev/sr*) for burning discs
      "cdrom"
    ];
    shell = pkgs.zsh;
    useDefaultShell = true;
  };

  # packages
  environment.systemPackages = with pkgs; [
    hicolor-icon-theme
  ];

  # fonts
  fonts.packages = with pkgs; [
    nerd-fonts.roboto-mono
    font-awesome
  ];

  programs = {
    zsh.enable = true;
  };

  virtualisation = {
    docker.enable = true;
  };

  hardware.bluetooth.enable = true;
  services.blueman.enable = true;

  # IPU6 webcam (Alder Lake + OV2740): the in-tree intel-ipu6 driver,
  # libcamera's software ISP and PipeWire's libcamera plugin offer it to apps.
  # The driver also exposes 32 raw /dev/video* nodes that apps can't use; hide
  # them so camera pickers list only the real one. Match device.product.name:
  # WirePlumber runs device rules before api.v4l2.cap.* is populated.
  services.pipewire.wireplumber.extraConfig."50-hide-ipu6-raw" = {
    "monitor.v4l2.rules" = [
      {
        matches = [ { "device.product.name" = "ipu6"; } ];
        actions.update-props."device.disabled" = true;
      }
    ];
  };

  # LJCA + IPU6 lose sensor/firmware state across S4 resume; rebuild the
  # affected in-tree drivers with the resume fixes so the camera survives
  # suspend-then-hibernate (see ./ipu6-resume-fix).
  boot.extraModulePackages = [
    (config.boot.kernelPackages.callPackage ./ipu6-resume-fix { })
  ];

  # VA-API for the Alder Lake iGPU. This is video decode/encode only -- it is
  # not a rendering driver, so it does nothing for game framerates (Vulkan
  # comes from Mesa's ANV). Wanted for hardware-accelerated video playback and
  # for Steam Remote Play's stream encoder.
  hardware.graphics.extraPackages = with pkgs; [
    intel-media-driver
  ];

  modules = {
    comma.enable = true;
    gaming.enable = true;
    nix.enable = true;
    pipewire.enable = true;
    ssh.enable = true;
    stylix.enable = true;
    tailscale.enable = true;
    keyd.enable = true;
    net-merge.enable = true;
    utils = {
      enable = true;
      gui.enable = true;
    };
  };

  # This option defines the first version of NixOS you have installed on this particular machine,
  # and is used to maintain compatibility with application data (e.g. databases) created on older NixOS versions.
  #
  # Most users should NEVER change this value after the initial install, for any reason,
  # even if you've upgraded your system to a new NixOS release.
  #
  # This value does NOT affect the Nixpkgs version your packages and OS are pulled from,
  # so changing it will NOT upgrade your system - see https://nixos.org/manual/nixos/stable/#sec-upgrading for how
  # to actually do that.
  #
  # This value being lower than the current NixOS release does NOT mean your system is
  # out of date, out of support, or vulnerable.
  #
  # Do NOT change this value unless you have manually inspected all the changes it would make to your configuration,
  # and migrated your data accordingly.
  #
  # For more information, see `man configuration.nix` or https://nixos.org/manual/nixos/stable/options#opt-system.stateVersion .
  system.stateVersion = "25.11"; # Did you read the comment?
}
