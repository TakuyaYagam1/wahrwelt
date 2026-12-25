{
  config,
  homeLibs,
  lib,
  pkgs,
  ...
}:

let
  packageSet =
    if lib.hasAttrByPath [ "wahrwelt" "meowrch" ] pkgs then
      pkgs.wahrwelt.meowrch
    else if lib.hasAttrByPath [ "mysetup" "meowrch" ] pkgs then
      pkgs.mysetup.meowrch
    else
      import ../../pkgs/meowrch { inherit pkgs; };

  inherit (packageSet) mewline pawlette;
  meowrchThemes = packageSet.meowrch-themes;
  meowrchScripts = packageSet.meowrch-scripts;
  fabricCli = packageSet.fabric-cli;
  meowrchTools = packageSet.meowrch-tools;

  controlCenter = pkgs.writeShellApplication {
    name = "meowrch-control-center";
    runtimeInputs = [
      pkgs.rofi
      fabricCli
      pkgs.pavucontrol
    ];
    text = ''
      choice=$(printf '%s\n' Network Bluetooth Sound Wallpapers Themes |
        rofi -dmenu -no-custom -p 'Meowrch') || exit 0
      case "$choice" in
        Network) widget=network ;;
        Bluetooth) widget=bluetooth ;;
        Sound) exec pavucontrol ;;
        Wallpapers) widget=wallpapers ;;
        Themes) widget=pawlette-themes ;;
        *) exit 1 ;;
      esac
      exec fabric-cli invoke-action mewline dynamic-island-open "$widget"
    '';
  };

  mewlineConfig = pkgs.writeText "meowrch-mewline-config.json" (
    builtins.toJSON {
      theme = {
        name = "pawlette-catppuccin-mocha";
      };
    }
  );

  rofiTheme = ''
    * {
      bg-col: #1e1e2e;
      bg-col-light: #313244;
      border-col: #b4befe;
      selected-col: #45475a;
      blue: #89b4fa;
      fg-col: #cdd6f4;
      grey: #6c7086;
      width: 600px;
      font: "JetBrainsMono Nerd Font 11";
      background-color: transparent;
      text-color: @fg-col;
    }

    window {
      width: 700px;
      border: 2px;
      border-radius: 12px;
      border-color: @border-col;
      background-color: @bg-col;
    }

    mainbox, inputbar, listview, element, element-icon, element-text {
      background-color: transparent;
    }

    inputbar {
      padding: 18px;
      children: [ prompt, entry ];
    }

    prompt {
      padding: 6px 12px;
      text-color: @bg-col;
      background-color: @blue;
      border-radius: 6px;
    }

    entry {
      padding: 6px 12px;
      text-color: @fg-col;
    }

    listview {
      padding: 0 18px 18px;
      columns: 2;
      lines: 5;
    }

    element {
      padding: 8px;
      border-radius: 6px;
      text-color: @fg-col;
    }

    element selected {
      background-color: @selected-col;
      text-color: @fg-col;
    }

    element-text, element-icon {
      background-color: inherit;
      text-color: inherit;
    }
  '';

  rofiConfig = ''
    configuration {
      modi: "drun,run,filebrowser";
      show-icons: true;
      icon-theme: "Papirus-Dark";
      matching: "fuzzy";
      sort: true;
      sorting-method: "fzf";
      disable-history: false;
      hide-scrollbar: true;
      terminal: "${pkgs.kitty}/bin/kitty";
    }
    @theme "meowrch"
  '';
in
{
  options.meowrch.enable = lib.mkEnableOption "the Meowrch desktop profile" // {
    default = true;
  };

  config = lib.mkIf config.meowrch.enable {
    home = {
      packages = [
        mewline
        pawlette
        fabricCli
        meowrchScripts
        meowrchTools
        controlCenter
        pkgs.rofi
        pkgs.brightnessctl
        pkgs.pamixer
        pkgs.playerctl
        pkgs.libnotify
        pkgs.networkmanager
        pkgs.bluez
        pkgs.upower
        pkgs.wl-clipboard
        pkgs.cliphist
      ];

      file = {
        ".config/meowrch/bin" = {
          source = "${meowrchScripts}/bin";
          recursive = true;
          executable = true;
          force = true;
        };
        ".local/share/wallpapers/meowrch" = {
          source = "${meowrchThemes}/share/wallpapers/meowrch";
          recursive = true;
          force = true;
        };
      };

      activation.meowrchSeedMewline = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
        ${homeLibs.dotfiles.mutableJsonShellHelpers}
        ensure_real_directory "$HOME/.cache/meowrch" || exit $?
        ensure_real_directory "$HOME/.cache/meowrch/mewline" || exit $?
        seed_if_missing "$HOME/.cache/meowrch/mewline/config.json" ${mewlineConfig} || exit $?
      '';
    };

    xdg.configFile = {
      "meowrch/hyprlock.conf".source = "${pkgs.hyprlock}/share/hypr/hyprlock.conf";
      "rofi/config.rasi".text = rofiConfig;
      "rofi/themes/meowrch.rasi".text = rofiTheme;
      "rofi/selecting.rasi".text = ''
        @import "${config.xdg.configHome}/rofi/themes/meowrch.rasi"
        configuration { show-icons: true; }
      '';
    };

    systemd.user.services.mewline = {
      Unit = {
        Description = "Mewline dynamic island bar";
        After = [ "graphical-session.target" ];
        PartOf = [ "graphical-session.target" ];
      };
      Service = {
        ExecStart = "${mewline}/bin/mewline";
        Restart = "on-failure";
        RestartSec = 3;
        Environment = [ "XDG_CONFIG_HOME=${config.xdg.configHome}" ];
      };
    };
  };
}
