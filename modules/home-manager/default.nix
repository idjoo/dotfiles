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
    ./ai
    ./atuin
    ./bitwarden
    ./btop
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
    ./password-store
    ./polybar
    ./rofi
    ./ssh
    ./sops
    ./stylix
    ./tmux
    ./zsh
    ./zoxide
    ./utils
  ];

  home.shellAliases = {
    n = "nvim ${config.home.homeDirectory}/note.md";
    c = "${pkgs.libqalculate}/bin/qalc";
    vim = "nvim";

    # nix
    nix-shell = "${pkgs.nix-output-monitor}/bin/nom-shell --command zsh";

    # gcloud
    gp = "gcloud projects list --format='value(projectId)' | ${pkgs.fzf}/bin/fzf --height=25% --layout=reverse --border | xargs -r gcloud config set project";
    ga = "gcloud auth list --format='value(account)' | ${pkgs.fzf}/bin/fzf --height=25% --layout=reverse --border | xargs -r gcloud config set account";

    # tmux
    t = "${pkgs.tmux}/bin/tmux";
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
