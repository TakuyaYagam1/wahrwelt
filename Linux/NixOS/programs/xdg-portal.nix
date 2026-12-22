{
  config,
  lib,
  wahrweltLib,
  pkgs,
  ...
}:

let
  fileChooser = lib.mkDefault [
    "luciole"
    "gtk"
  ];
in
{
  config = lib.mkIf (wahrweltLib.presets.desktopOrMore config.wahrwelt) {
    xdg.portal = {
      enable = lib.mkDefault true;
      xdgOpenUsePortal = lib.mkDefault true;

      extraPortals = with pkgs; [
        # NixOS installs portal packages system-wide and registers their D-Bus services.
        luciole
        xdg-desktop-portal-gtk
        xdg-desktop-portal-hyprland
      ];

      config = {
        common = {
          default = lib.mkDefault [ "gtk" ];
          "org.freedesktop.impl.portal.FileChooser" = fileChooser;
        };
        hyprland = {
          default = lib.mkDefault [
            "hyprland"
            "gtk"
          ];
          "org.freedesktop.impl.portal.FileChooser" = fileChooser;
          "org.freedesktop.impl.portal.Settings" = lib.mkDefault [ "gtk" ];
        };
      };
    };
  };
}
