{ pkgs }: {
  enable = true;
  polarity = "dark";

  image = pkgs.fetchurl {
    url = "https://images.pexels.com/photos/1072179/pexels-photo-1072179.jpeg";
    sha256 = "sha256-RqhRCDrgC/7oFu5UZ5nj5FHIib2yzbZ94SpGF54Tm08=";
  };

  base16Scheme = "${pkgs.base16-schemes}/share/themes/catppuccin-frappe.yaml";

  override = {
    base00 = "#293329"; # base
    base01 = "#3e4d3e"; # mantle
    base02 = "#5f6d5f"; # surface0
    base03 = "#738b73"; # surface1
    base04 = "#5f7f6b"; # surface2
  };

  fonts = {
    serif = {
      package = pkgs.dejavu_fonts;
      name = "DejaVu Serif";
    };

    sansSerif = {
      package = pkgs.dejavu_fonts;
      name = "DejaVu Sans";
    };

    monospace = {
      package = pkgs.nerd-fonts.roboto-mono;
      name = "RobotoMono Nerd Font Mono";
    };

    emoji = {
      package = pkgs.noto-fonts-color-emoji;
      name = "Noto Color Emoji";
    };
  };
}
