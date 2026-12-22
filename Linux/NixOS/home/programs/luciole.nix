{
  config,
  inputs,
  lib,
  pkgs,
  wahrwelt,
  ...
}:

let
  inherit (config.xdg) configHome stateHome;
  fileTypes = lib.genAttrs [
    "inode/directory"
    "application/zip"
    "application/x-tar"
    "application/x-7z-compressed"
    "application/vnd.rar"
    "application/x-rar"
    "application/x-rar-compressed"
    "application/x-compressed-tar"
    "application/x-bzip2-compressed-tar"
    "application/x-bzip-compressed-tar"
    "application/x-xz-compressed-tar"
    "application/x-zstd-compressed-tar"
    "application/gzip"
    "application/x-bzip2"
    "application/x-xz"
    "application/zstd"
  ] (_: [ "dev.noctalia.luciole.desktop" ]);
  palette = {
    caelestia = "${stateHome}/caelestia/scheme.json";
    end4 = "${stateHome}/quickshell/user/generated/colors.json";
  }
  // lib.optionalAttrs (wahrwelt.noctalia.version == "v4") {
    noctalia = "${configHome}/noctalia/colors.json";
  };
  activeShell = "${stateHome}/wahrwelt/active-shell";
  session = [ "graphical-session.target" ];
in
{
  imports = [ inputs.luciole.homeModules.default ];

  xdg.mimeApps = {
    enable = true;
    defaultApplications = fileTypes;
    associations.added = fileTypes;
  };

  programs.luciole = {
    enable = true;
    settings.browser = {
      terminal_command = "kitty";
      archive_format = "tar_gzip";
      thumbnail_policy = "all";
      thumbnail_max_file_mib = 1024;
    };
  };

  # Noctalia v5 renders its own template. For the other shells follow their
  # generated palettes and the selected profile, without restarting Luciole.
  systemd.user.paths.luciole-colors = {
    Unit = {
      Description = "Watch the active shell palette for Luciole";
      PartOf = session;
    };
    Path.PathChanged = [ activeShell ] ++ builtins.attrValues palette;
    Install.WantedBy = session;
  };
  systemd.user.services.luciole-colors = {
    Unit.Description = "Apply the active shell palette to Luciole";
    Service = {
      Type = "oneshot";
      ExecStart = "${pkgs.python3}/bin/python3 ${./luciole-colors.py}";
      Environment = [
        "LUCIOLE_SHELL=${activeShell}"
        "LUCIOLE_COLORS=${configHome}/luciole/colors.toml"
      ]
      ++ lib.mapAttrsToList (name: path: "LUCIOLE_${name}=${path}") palette;
    };
    Install.WantedBy = session;
  };
}
