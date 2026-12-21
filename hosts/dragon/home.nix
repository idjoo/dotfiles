# Dragon - OCI ARM cloud VM home-manager configuration
{
  pkgs,
  outputs,
  config,
  ...
}:
{
  imports = [
    outputs.homeModules
  ];

  home = {
    username = "${outputs.lib.username}";
    homeDirectory = "/home/${outputs.lib.username}";
    sessionVariables = {
      GOPATH = "${config.xdg.dataHome}/go";
      npm_config_cache = "${config.xdg.cacheHome}/npm";
    };

    packages = with pkgs; [
      (google-cloud-sdk.withExtraComponents [
        google-cloud-sdk.components.gke-gcloud-auth-plugin
        google-cloud-sdk.components.log-streaming
      ])
    ];
  };

  programs.home-manager.enable = true;
  programs.git.enable = true;

  modules = {
    nh.enable = true;
    stylix.enable = true;
    utils = {
      enable = true;
      nix.enable = true;
      cli.enable = true;
    };
    atuin.enable = true;
    direnv.enable = true;
    eza.enable = true;
    git = {
      enable = true;
      email = "vian@idjo.cc";
    };
    gpg.enable = true;
    lazygit.enable = true;
    bitwarden = {
      enable = true;
      pinentry = pkgs.pinentry-curses;
    };
    neovim.enable = true;
    sops.enable = true;
    ssh.enable = true;
    tmux.enable = true;
    zoxide.enable = true;
    zsh.enable = true;
    ai.enable = true;
    gt = {
      enable = true;
      tokenSecret = "apiKeys/giteaDragon";
    };
  };

  systemd.user.startServices = "sd-switch";

  home.stateVersion = "23.11";
}
