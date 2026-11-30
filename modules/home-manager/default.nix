{
  pkgs,
  config,
  outputs,
  ...
}:
{
  nixpkgs.config.allowUnfree = true;

  # home-manager master tracks nixos-unstable, whose release number moves
  # ahead of home-manager's own until home-manager catches up.
  home.enableNixpkgsReleaseCheck = false;

  # List your module files here
  imports = [
    ./agent-browser
    ./ai
    ./atuin
    ./bitwarden
    ./btop
    ./cava
    ./direnv
    ./dunst
    ./eza
    ./firefox
    ./flameshot
    ./fzf
    ./ghostty
    ./git
    ./go
    ./gpg
    ./herbstluftwm
    ./herdr
    ./lazygit
    ./neovim
    ./nh
    ./playwright
    ./nushell
    ./password-store
    ./polybar
    ./qutebrowser
    ./rofi
    ./ssh
    ./sops
    ./stylix
    ./tmux
    ./urxvt
    ./wezterm
    ./zen-browser
    ./zsh
    ./zoxide
    ./utils
  ];

  home.shellAliases = {
    rebuild =
      if pkgs.stdenv.hostPlatform.isDarwin then
        "${pkgs.nh}/bin/nh darwin switch ~/Dotfiles"
      else
        "${pkgs.nh}/bin/nh os switch";
    n = "nvim ${config.home.homeDirectory}/note.md";
    c = "${pkgs.libqalculate}/bin/qalc";
    vim = "nvim";

    # nix
    nix-shell = "${pkgs.nix-output-monitor}/bin/nom-shell --command zsh";

    # work
    spindo-dev-dashboard = ''xdg-open "https://console.cloud.google.com/monitoring/dashboards/builder/afa6b769-7933-4f81-9d52-7735bfcb79a9;startTime=$(date -u -d yesterday +"%Y-%m-%dT10:30:00Z");endTime=$(date -u +"%Y-%m-%dT10:30:00Z")?project=prj-sap-dev-398404"'';
    spindo-prod-dashboard = ''xdg-open "https://console.cloud.google.com/monitoring/dashboards/builder/5deb3680-dcd5-4a70-8749-c84dfd2efcd3;startTime=$(date -u -d yesterday +"%Y-%m-%dT10:30:00Z");endTime=$(date -u +"%Y-%m-%dT10:30:00Z")?project=prj-sap-prod-398404"'';
    spindo-dev-snapshot = ''xdg-open "https://console.cloud.google.com/compute/snapshots?referrer=search&project=prj-sap-dev-398404&pageState=(%22snapshots%22:(%22s%22:%5B(%22i%22:%22creationTimestamp%22,%22s%22:%221%22),(%22i%22:%22name%22,%22s%22:%220%22)%5D))"'';
    spindo-prod-snapshot = ''xdg-open "https://console.cloud.google.com/compute/snapshots?referrer=search&project=prj-sap-prod-398404&pageState=(%22snapshots%22:(%22s%22:%5B(%22i%22:%22creationTimestamp%22,%22s%22:%221%22),(%22i%22:%22name%22,%22s%22:%220%22)%5D))"'';

    mount-gdrive = "${pkgs.rclone} mount gdrive:/ ~/documents/drive";

    # k8s
    kc = "${pkgs.kubectx}/bin/kubectx";
    kn = "${pkgs.kubectx}/bin/kubens";

    # gcloud
    gp = "gcloud projects list --format='value(projectId)' | ${pkgs.fzf}/bin/fzf --height=25% --layout=reverse --border | xargs -r gcloud config set project";
    ga = "gcloud auth list --format='value(account)' | ${pkgs.fzf}/bin/fzf --height=25% --layout=reverse --border | xargs -r gcloud config set account";
    gcurl = "curl -H \"Authorization: Bearer $(gcloud auth print-access-token)\"";

    # tmux
    t = "${pkgs.tmux}/bin/tmux";
    tn = "${pkgs.tmux}/bin/tmux new";
    ta = "${pkgs.tmux}/bin/tmux attach -t 0";
  };

  home.sessionVariables = {
    OMB_DATA_DIR = "${config.xdg.dataHome}/omb";
  };

  home.sessionPath = [
    "${config.home.homeDirectory}/.local/bin"
  ];

  home.packages = [
    pkgs.nixd
  ];
}
