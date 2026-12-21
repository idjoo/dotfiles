{
  pkgs,
  lib,
  config,
  ...
}:
with lib;
let
  cfg = config.modules.polybar;

  herbstluftwm = pkgs.writeShellScriptBin "herbstluftwm.sh" ''
    MON_IDX="0"
    mapfile -t MONITOR_LIST < <(${pkgs.polybar}/bin/polybar --list-monitors | ${pkgs.coreutils}/bin/cut -d":" -f1)
    for (( i=0; i<$((''${#MONITOR_LIST[@]})); i++ )); do
      [[ ''${MONITOR_LIST[''${i}]} == "$MONITOR" ]] && MON_IDX="$i"
    done;

    herbstclient --idle "tag_*" 2>/dev/null | {
      while true; do
        # Read tags into $tags as array
        IFS=$'\t' read -ra tags <<< "$(herbstclient tag_status "''${MON_IDX}")"

        {
          for i in "''${tags[@]}" ; do
            # Read the prefix from each tag and render them according to that prefix
            case ''${i:0:1} in
              '.')
                # the tag is empty
                # echo "%{A1:herbstclient focus_monitor ''${MON_IDX}; herbstclient use ''${i:1}:}%{B#4c594c} ''${i:1} %{B-}%{A}"
                echo "%{F#4C594C}  %{F-}"
                ;;

              ':')
                # the tag is not empty
                # echo "%{A1:herbstclient focus_monitor ''${MON_IDX}; herbstclient use ''${i:1}:}%{B#354535} ''${i:1} %{B-}%{A}"
                echo "%{F#4C594C}  %{F-}"
                ;;

              '#')
                # the tag is viewed on the specified MONITOR and it is focused.
                # echo "%{A1:herbstclient focus_monitor ''${MON_IDX}; herbstclient use ''${i:1}:}%{B#738f54} ''${i:1} %{B-}%{A}"
                echo "%{F#738F54}  %{F-}"
                ;;

              '!')
                # urgent window
                # echo "%{A1:herbstclient focus_monitor ''${MON_IDX}; herbstclient use ''${i:1}:}%{B#D16969} ''${i:1} %{B-}%{A}"
                echo "%{F#D16969}  %{F-}"
                ;;

              '+')
                # the tag is viewed on the specified MONITOR, but this monitor is not focused.
                ;;

              '-')
                # the tag is viewed on a different MONITOR, but this monitor is not focused.
                ;;

              '%')
                # the tag is viewed on a different MONITOR and it is focused.
                ;;
            esac

            # focus the monitor of the current bar before switching tags
            # echo "%{A1:herbstclient focus_monitor ''${MON_IDX}; herbstclient use ''${i:1}:}  ''${i:1}  %{A -u -o F- B-}"
          done

          # reset foreground and background color to default
          echo "%{F-}%{B-}"
        } | tr -d "\n"

        echo

        # wait for next event from herbstclient --idle
        read -r || break
      done
    } 2>/dev/null
  '';

  pipewire = pkgs.writeShellScriptBin "pipewire.sh" ''
    VOLUME_HUMAN=$(${pkgs.pamixer}/bin/pamixer --get-volume-human)
    [ "$VOLUME_HUMAN" == "muted" ] && echo "🔇 $VOLUME_HUMAN" && exit 0

    VOLUME=$(${pkgs.pamixer}/bin/pamixer --get-volume)
    [ "$VOLUME" -ge 67 ] && echo "🔊 $VOLUME%" && exit 0
    [ "$VOLUME" -ge 34 ] && echo "🔉 $VOLUME%" && exit 0
    [ "$VOLUME" -ge 1  ] && echo "🔈 $VOLUME%" && exit 0
    [ "$VOLUME" -eq 0  ] && echo "🔈 $VOLUME%" && exit 0
  '';
  # Prints "N/A" only when there is no default route at all, i.e. neither
  # wifi nor wired/tethering is providing connectivity. The internal/network
  # modules stay blank when their own interface is down, so this is the single
  # "truly offline" indicator.
  networkOffline = pkgs.writeShellScriptBin "network-offline.sh" ''
    if ${pkgs.iproute2}/bin/ip route show default | ${pkgs.gnugrep}/bin/grep -q .; then
      exit 0
    fi
    echo "N/A"
  '';
in
{
  options.modules.polybar = {
    enable = mkEnableOption "polybar";
  };
  config = mkIf cfg.enable {
    # polybar's tray is XEmbed-only; snixembed hosts StatusNotifierItem icons
    # and re-embeds them into it.
    services.snixembed.enable = true;

    # Home Manager's unit PATH is only polybar + wrappers, so module scripts
    # (herbstclient in tags.sh, pavucontrol on click) can't be found. Give it
    # the user's profile and system paths.
    systemd.user.services.polybar.Service.Environment = mkForce [
      "PATH=${config.home.profileDirectory}/bin:/run/current-system/sw/bin:/run/wrappers/bin"
    ];

    services.polybar = {
      inherit (cfg) enable;

      # Backgrounded: the unit is Type=forking, so the start script must exit.
      script = "polybar main &";

      settings = {
        colors = {
          # config.stylix.palette.base00
          background.text = "#1f281f";
          background.alt = "#444";
        };

        "bar/main" = {
          width = "100%";
          height = 25;
          radius = 0.0;
          fixed.center = true;

          background = "#1f281f";
          foreground = "#${config.lib.stylix.colors.base05}";

          line.size = 0;
          border.size = 0;

          padding = {
            left = 1;
            right = 1;
          };

          module.margin = {
            left = 1;
            right = 1;
          };

          font = [
            "RobotoMono Nerd Font:pixelsize=11;2"
            "DankMono Nerd Font:pixelsize=13;2"
            "FiraCode Nerd Font:pixelsize=13;2"
            "Font Awesome 6 Free"
            "Font Awesome 6 Brands"
            "Noto Color Emoji:scale=10"
          ];

          modules = {
            left = "distro date xwindow";
            center = "hlwm";
            right = "backlight pipewire cpu memory temperature wired wireless offline battery tray";
          };
        };

        "global/wm" = {
          margin = {
            top = 0;
            bottom = 0;
          };
        };

        "module/distro" = {
          type = "custom/script";
          exec = ''echo ""'';
        };

        "module/date" = {
          type = "internal/date";
          interval = 5;
          date = "%A, %d-%b-%y";
          time = "%H:%M";
          label = "%date% %time%";
          format = {
            text = "🗓️ <label>";
            background = "#${config.lib.stylix.colors.base02}";
            padding = 1;
          };
        };

        "module/xwindow" = {
          type = "internal/xwindow";
          label = "%title:0:60:...%";
        };

        "module/hlwm" = {
          type = "custom/script";
          exec = "${herbstluftwm}/bin/herbstluftwm.sh";
          tail = true;
        };

        # "module/bluetooth" = {
        #   type = "custom/script";
        #   exec = "${pkgs.rofi-bluetooth}/bin/rofi-bluetooth --status";
        #   interval = 1;
        # };

        "module/backlight" = {
          type = "internal/backlight";
          use.actual-brightness = true;
          label = "%percentage%%";
          format = {
            text = "🌞 <label>";
            padding = 1;
          };
        };

        "module/pipewire" = {
          type = "custom/script";
          exec = "${pipewire}/bin/pipewire.sh";
          label = "%output%";
          interval = 2;
          format = {
            text = "<label>";
            padding = 1;
          };
        };

        "module/cpu" = {
          type = "internal/cpu";
          interval = 0.5;
          format = {
            text = "<ramp-load> <label>";
            padding = 1;
          };
          ramp.load = {
            text = [
              "▁"
              "▂"
              "▃"
              "▄"
              "▅"
              "▆"
              "▇"
              "█"
            ];
            foreground = "#${config.lib.stylix.colors.base0C}";
          };
        };

        "module/memory" = {
          type = "internal/memory";
          interval = 2;
          label = "%percentage_used%%";
          format.padding = 1;
          format.prefix = {
            text = "󰍛  ";
            foreground = "#${config.lib.stylix.colors.base0D}";
            font = 3;
          };
        };

        "module/temperature" = {
          type = "internal/temperature";
          thermal.zone = 0;
          warn.temperatur = 90;

          format = {
            text = "<ramp> <label>";
            warn = "<ramp> <label-warn>";
            padding = 1;
          };

          label = {
            text = "%temperature-c%";
            warn = {
              text = "%temperature-c%";
              foreground = "#${config.lib.stylix.colors.base0E}";
            };
          };

          ramp = {
            text = [
              ""
              ""
              ""
              ""
              ""
            ];
            foreground = "#${config.lib.stylix.colors.base0E}";
          };
        };

        "module/wired" = {
          type = "internal/network";
          interface-type = "wired";

          format = {
            connected = {
              text = "<label-connected>";
              prefix = {
                text = "󰈀 ";
                foreground = "#${config.lib.stylix.colors.base0F}";
              };
            };
            disconnected = "";
            padding = 1;
          };

          label = {
            connected = "%ifname%";
            disconnected = "";
          };
        };

        "module/wireless" = {
          type = "internal/network";
          interface-type = "wireless";

          format = {
            connected = "<ramp-signal> <label-connected>";
            disconnected = "";
            padding = 1;
          };

          label.connected = "%essid%";

          ramp.signal = {
            text = [ "🛜" ];
            foreground = "#${config.lib.stylix.colors.base0F}";
          };
        };

        "module/offline" = {
          type = "custom/script";
          exec = "${networkOffline}/bin/network-offline.sh";
          interval = 3;
          format = {
            text = "<label>";
            foreground = "#${config.lib.stylix.colors.base0F}";
            padding = 1;
          };
        };

        "module/tray" = {
          type = "internal/tray";
          tray.spacing = 4;
          tray.size = "66%";
          format.padding = 1;
        };

        "module/battery" = {
          type = "internal/battery";
          full.at = 100;
          low.at = 20;
          adapter = "AC";
          battery = "BAT0";

          format = {
            charging = "<animation-charging> <label-charging>";
            discharging = "<animation-discharging> <label-discharging>";
            full.prefix = {
              text = "";
              foreground = "#${config.lib.stylix.colors.base0B}";
            };
            padding = 1;
          };

          animation = {
            charging = {
              text = [
                "󰢜"
                "󰂆"
                "󰂇"
                "󰂈"
                "󰢝"
                "󰂉"
                "󰢞"
                "󰂊"
                "󰂋"
                "󰂅"
              ];
              foreground = "#${config.lib.stylix.colors.base0B}";
            };

            discharging = {
              text = [
                "󰁹"
                "󰂂"
                "󰂁"
                "󰂀"
                "󰁿"
                "󰁾"
                "󰁽"
                "󰁼"
                "󰁻"
                "󰁺"
              ];
              foreground = "#${config.lib.stylix.colors.base08}";
            };
          };
        };
      };
    };
  };
}
