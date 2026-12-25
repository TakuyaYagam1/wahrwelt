{
  config,
  lib,
  wahrweltLib,
  pkgs,
  pkgs-stable,
  ...
}:

let
  cfg = config.wahrwelt;
  packageSets = import ../lib/package-sets.nix {
    inherit
      lib
      pkgs
      pkgs-stable
      ;
  };
  presetPackages = packageSets.forPreset (wahrweltLib.presets.fromConfig cfg);
in
{
  config = wahrweltLib.mkIfPresetOrMore "developer" cfg {
    environment.systemPackages = presetPackages.developmentPackages;

    environment.variables = {
      PLAYWRIGHT_BROWSERS_PATH = "${pkgs.playwright-driver.browsers}";
      PLAYWRIGHT_SKIP_VALIDATE_HOST_REQUIREMENTS = "true";
    };
  };
}
