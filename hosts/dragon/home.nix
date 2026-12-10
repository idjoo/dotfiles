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
    password-store.enable = true;
    ai.enable = true;
  };

  # Gitea (git.idjo.cc): tea and gt share dragon's personal access token from sops.
  # tea reads a templated config; gt keeps its own credential store, so a oneshot
  # logs it in from the same secret after sops-nix has decrypted it.
  sops.secrets."apiKeys/giteaDragon" = { };
  sops.templates."tea-config.yml" = {
    path = "${config.xdg.configHome}/tea/config.yml";
    content = builtins.toJSON {
      logins = [
        {
          name = "idjo";
          url = "https://git.idjo.cc";
          token = config.sops.placeholder."apiKeys/giteaDragon";
          default = true;
          ssh_host = "git.idjo.cc";
          ssh_key = "${config.home.homeDirectory}/.ssh/id_ed25519";
          user = "idjo";
        }
      ];
      preferences.editor = false;
    };
  };

  systemd.user = {
    startServices = "sd-switch";
    services.gt-login = {
      Unit = {
        Description = "Log gt in to git.idjo.cc with the sops token";
        After = [ "sops-nix.service" ];
        Requires = [ "sops-nix.service" ];
        X-Restart-Triggers = [ (builtins.hashFile "sha256" config.sops.defaultSopsFile) ];
      };
      Service = {
        Type = "oneshot";
        ExecStart = "${pkgs.writeShellScript "gt-login" ''
          ${pkgs.gitea-cli}/bin/gt auth login --host https://git.idjo.cc --with-token \
            --credential-store file --yes < ${config.sops.secrets."apiKeys/giteaDragon".path}
        ''}";
      };
      Install.WantedBy = [ "default.target" ];
    };
  };

  home.stateVersion = "23.11";
}
