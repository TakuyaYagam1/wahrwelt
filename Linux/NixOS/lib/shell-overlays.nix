{ inputs }:

let
  shellPackagesFor =
    {
      prev,
      system ? prev.stdenv.hostPlatform.system,
    }:
    let
      # Upstream uses the Git SHA for Nix but builds a Python wheel named caelestia-1.
      pins = import ./preset-inputs.nix { preset = "desktop"; };
      cliVersion = prev.lib.removePrefix "v" (builtins.baseNameOf pins.caelestia-cli.url);
      cli = inputs.caelestia-cli.packages.${system}.default.overridePythonAttrs (old: {
        pname = "caelestia";
        version = cliVersion;
        env = old.env // {
          SETUPTOOLS_SCM_PRETEND_VERSION = cliVersion;
        };
      });
    in
    {
      caelestia-cli = cli;
      caelestia-shell = inputs.caelestia-shell.packages.${system}.with-cli.override {
        caelestia-cli = cli;
      };
      luciole = inputs.luciole.packages.${system}.default;
      noctalia = inputs.noctalia.packages.${system}.default;
      quickshell = inputs.quickshell.packages.${system}.default;
    };

  shellPackagesOverlay =
    _final: prev:
    let
      shellPackages = shellPackagesFor { inherit prev; };
      wahrweltPackages = (prev.wahrwelt or (prev.mysetup or { })) // shellPackages;
    in
    shellPackages
    // {
      wahrwelt = wahrweltPackages;
      mysetup = wahrweltPackages;
    };

  valkeyNoCheckOverlay = _final: prev: {
    valkey = prev.valkey.overrideAttrs (_: {
      # Noctalia pulls Valkey through its graph; upstream checks are flaky on this pinned nixpkgs.
      doCheck = false;
    });
  };
in
{
  inherit
    shellPackagesFor
    shellPackagesOverlay
    valkeyNoCheckOverlay
    ;
}
