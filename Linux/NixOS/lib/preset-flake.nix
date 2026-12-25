{
  inputs,
  preset,
  nixosRoot,
}:

let
  inherit (inputs)
    home-manager
    nixpkgs
    nixpkgs-stable
    self
    ;

  system = "x86_64-linux";
  layout = import ./layout.nix { inherit nixosRoot; };
  expectedInputNames = builtins.attrNames (import ./preset-inputs.nix { inherit preset; });
  actualInputNames = builtins.filter (name: name != "self") (builtins.attrNames inputs);

  inputsForModules = inputs // {
    mysetup = self;
    wahrwelt = self;
  };

  wahrweltLib = import ./mysetup.nix {
    inherit (nixpkgs) lib;
  };

  adaptV1ToV2HostArgs = import ./migrations/v1_to_v2/legacy-hashed-password.nix {
    inherit (nixpkgs) lib;
  };

  mkSystemContext =
    targetSystem:
    let
      pkgs-stable = import nixpkgs-stable {
        localSystem = targetSystem;
        config = {
          allowUnfree = true;
          permittedInsecurePackages = import ./permitted-insecure-packages.nix;
        };
      };

      overlays = import ./flake-overlays.nix {
        inputs = inputsForModules;
        system = targetSystem;
        inherit preset;
      };

      flakeModules = import ./flake-modules.nix {
        inherit
          wahrweltLib
          overlays
          pkgs-stable
          ;
        inputs = inputsForModules;
      };
    in
    {
      inherit
        flakeModules
        overlays
        pkgs-stable
        ;
    };

  defaultContext = mkSystemContext system;

  baseMkWahrweltHost = import ./mk-host.nix {
    inherit
      home-manager
      wahrweltLib
      nixpkgs
      nixpkgs-stable
      preset
      ;
    inputs = inputsForModules;
  };

  mkWahrweltHost =
    args:
    let
      hostVars = if builtins.isAttrs args.hostVars then args.hostVars else import args.hostVars;
      selectedPreset = wahrweltLib.presets.fromConfig hostVars;
    in
    if preset != "full" && selectedPreset != preset then
      throw "Wahrwelt preset flake '${preset}' cannot build host preset '${selectedPreset}'"
    else
      baseMkWahrweltHost (adaptV1ToV2HostArgs args);

  mkMySetupHost = mkWahrweltHost;

  flakeOutputs = import ./flake-packages.nix {
    inherit
      inputs
      layout
      nixpkgs
      system
      ;
  };

  presetHostVars =
    let
      defaults = import (nixosRoot + "/hosts/NixOS/host-vars.nix");
    in
    defaults
    // {
      packages = (defaults.packages or { }) // {
        inherit preset;
      };
      features = (defaults.features or { }) // {
        # Force evaluation of the optional stable package set in the personal CI host.
        ctfTools = preset == "personal";
        secureBoot = false;
      };
    };

  presetHost =
    if preset == "full" then
      null
    else
      mkWahrweltHost {
        inherit system;
        hostname = "wahrwelt-${preset}-check";
        hostVars = presetHostVars;
        extraModules = [
          (_: {
            fileSystems."/" = {
              device = "none";
              fsType = "tmpfs";
            };
          })
        ];
      };

  # Exercise the packages selected by the host, including local overrides.
  personalDependencies =
    let
      inherit (presetHost) config pkgs;
      home = config.home-manager.users.${config.wahrwelt.user.username};
      systemPackage =
        name:
        pkgs.lib.findSingle (p: pkgs.lib.getName p == name) (throw "Missing ${name} in personal")
          (throw "Multiple ${name} packages in personal")
          config.environment.systemPackages;
      python = systemPackage "python3";
      conan = systemPackage "conan";
      inherit (pkgs.wahrwelt) meowrch;
    in
    pkgs.runCommand "wahrwelt-personal-dependencies" { } ''
      export HOME="$TMPDIR"
      ${conan}/bin/conan --version
      test -s ${python.doc}/share/doc/python*/html/searchindex.js

      ${home.programs.caelestia.cli.package}/bin/caelestia --help >/dev/null
      test -x ${home.programs.caelestia.package}/bin/caelestia-shell
      ${home.home.file.".local/state/quickshell/.venv/bin/python3".source} -I -c \
        'import cv2, dbus, gi, material_color_utilities_python, materialyoucolor, pywayland'
      test -s ${home.xdg.configFile."quickshell/ii".source}/shell.qml
      test -s ${home.xdg.configFile."quickshell/end4-pC".source}/shell.qml

      test -x ${meowrch.mewline}/bin/mewline
      test -x ${meowrch.pawlette}/bin/pawlette
      test -x ${meowrch.fabric-cli}/bin/fabric-cli
      test -d ${meowrch.meowrch-tools}/bin
      ${meowrch.meowrch-scripts}/bin/meowrch-wallpaper --help >/dev/null
      test -n "$(find -L ${meowrch.meowrch-themes}/share/wallpapers/meowrch -type f -print -quit)"
      touch "$out"
    '';

  hosts =
    if preset == "full" then
      import ./hosts.nix {
        inherit mkWahrweltHost system;
      }
    else
      { };
in
assert
  builtins.length expectedInputNames == builtins.length actualInputNames
  && builtins.all (name: builtins.elem name actualInputNames) expectedInputNames
  || throw "Wahrwelt ${preset} flake inputs drifted from lib/preset-inputs.nix";
{
  lib = {
    inherit mkMySetupHost mkWahrweltHost;
    inherit wahrweltLib;
    mysetupLib = wahrweltLib;
    wahrwelt = wahrweltLib;
    mysetup = wahrweltLib;
  };

  nixosModules = rec {
    wahrwelt = defaultContext.flakeModules.wahrweltModule;
    mysetup = wahrwelt;
    default = wahrwelt;
  };

  packages.${system} = flakeOutputs.packages;
  checks.${system} =
    flakeOutputs.checks
    // (
      if preset == "full" then
        { }
      else
        {
          preset-host = presetHost.config.system.build.toplevel;
        }
    )
    // nixpkgs.lib.optionalAttrs (preset == "personal") {
      personal-dependencies = personalDependencies;
    };
  apps.${system} = flakeOutputs.apps;
  formatter.${system} = nixpkgs.legacyPackages.${system}.nixfmt-tree;
}
// hosts
