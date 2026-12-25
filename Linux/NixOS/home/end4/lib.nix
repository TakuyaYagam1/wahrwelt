{
  config ? null,
  lib,
  wahrweltConfig ? import ../../hosts/NixOS/host-vars.nix,
  pkgs,
  pkgs-stable,
}:

let
  homeLibs = import ../lib { inherit lib pkgs; };
  dotfilesLib = homeLibs.dotfiles;
  settings = import ./settings.nix {
    inherit wahrweltConfig;
    transparencyDefaults = homeLibs.transparency.perShell.end4;
  };
  runtime = (import ../../lib/package-sets.nix { inherit lib pkgs; }).runtime.end4;
  runtimeEnv =
    if config == null then
      null
    else
      import ./runtime-env.nix {
        inherit
          config
          homeLibs
          lib
          runtime
          ;
      };
  pythonEnv = import ./python-env.nix { pkgs = pkgs-stable; };
in
{
  inherit
    dotfilesLib
    homeLibs
    pythonEnv
    runtime
    runtimeEnv
    settings
    ;
}
