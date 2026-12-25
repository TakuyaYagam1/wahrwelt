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

  inherit (packageSet) pawlette;
  meowrchThemes = packageSet.meowrch-themes;
  themes = "${meowrchThemes}/share/pawlette";
  inherit (import ./wallpaper.nix { inherit pkgs packageSet; }) meowrchScripts background;
  theme = pkgs.writeShellApplication {
    name = "meowrch-theme";
    runtimeInputs = [
      pkgs.rofi
      pkgs.jq
      pkgs.coreutils
    ];
    text = builtins.readFile ./theme.sh;
    runtimeEnv.MEOWRCH_THEMES = themes;
  };

  mewline = packageSet.mewline.overrideAttrs (old: {
    postPatch = old.postPatch + ''
      # Use the merged, writable palette rather than the immutable stock theme.
      cd src/mewline
      rm styles/theme.scss
      sed -i 's|@use "../theme.scss"|@use "theme.scss"|' styles/*/*.scss
      substituteInPlace utils/theming.py \
        --replace-fail 'sass {cnst.MAIN_STYLE} {cnst.COMPILED_STYLE}' \
          'sass --load-path=\"{cnst.APP_CACHE_DIRECTORY}\" \"{cnst.MAIN_STYLE}\" \"{cnst.COMPILED_STYLE}\"'
      substituteInPlace __main__.py \
        --replace-fail '# CSS will be recompiled by the styles monitor above' 'process_and_apply_css(app)'
      substituteInPlace widgets/dynamic_island/pawlette_themes.py \
        --replace-fail '["pawlette", "set-theme", theme_name]' '["${theme}/bin/meowrch-theme", theme_name]'
      cd ../..
    '';
  });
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
        Wallpapers) exec ${meowrchScripts}/bin/rofi-menus/wallpaper-selector.sh ;;
        Themes) exec ${theme}/bin/meowrch-theme ;;
        *) exit 1 ;;
      esac
      exec fabric-cli invoke-action mewline dynamic-island-open "$widget"
    '';
  };

  wallpaperConfig = pkgs.writeText "meowrch-wallpaper.conf" ''
    WALLPAPER_IMAGE_DIRS+=("$HOME/Pictures/Wallpapers")
    WALLPAPER_VIDEO_DIRS+=("$HOME/Pictures/Wallpapers")
  '';

  mewlineConfig = pkgs.writeText "meowrch-mewline-config.json" (
    builtins.toJSON {
      theme = {
        name = "pawlette-catppuccin-mocha";
      };
    }
  );

  rofiTheme = ''
    @import "${config.xdg.configHome}/meowrch/palette.rasi"
    * {
      bg-col: @main-bg;
      border-col: @main-br;
      selected-col: @select-bg;
      blue: @main-br;
      fg-col: @main-fg;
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
      text-color: @select-fg;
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
        background
        theme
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
        ensure_real_directory "$HOME/.config/mewline" || exit $?
        ensure_real_directory "$HOME/.config/mewline/themes" || exit $?
        for palette in ${themes}/*/configs/mewline/themes/*.scss; do
          seed_if_missing "$HOME/.config/mewline/themes/''${palette##*/}" "$palette" || exit $?
        done
        seed_if_missing "$HOME/.config/mewline/config.json" ${mewlineConfig} || exit $?
        ensure_real_directory "$HOME/.config/meowrch" || exit $?
        seed_if_missing "$HOME/.config/meowrch/palette.rasi" ${themes}/catppuccin-mocha/configs/rofi/theme.rasi || exit $?
        seed_if_missing "$HOME/.config/meowrch/wallpaper.conf" ${wallpaperConfig} || exit $?
      '';
    };

    xdg.dataFile."meowrch/assets/random.png".source =
      "${meowrchScripts}/share/meowrch/assets/random.png";

    xdg.configFile = {
      "meowrch/hyprlock.conf".source = "${pkgs.hyprlock}/share/hypr/hyprlock.conf";
      "rofi/config.rasi".text = rofiConfig;
      "rofi/themes/meowrch.rasi".text = rofiTheme;
      "rofi/selecting.rasi".text = ''
        @import "${config.xdg.configHome}/rofi/themes/meowrch.rasi"
        configuration { show-icons: true; }
        listview { lines: 4; columns: 2; }
        element-icon { size: 88px; }
        element-text { vertical-align: 0.5; }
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
