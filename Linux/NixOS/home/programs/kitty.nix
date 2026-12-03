{ homeLibs, ... }:

let
  kittyDir = "\${XDG_CONFIG_HOME:-$HOME/.config}/kitty";
in
{
  home.sessionVariables.TERMINAL = "kitty";

  home.activation.kittySeedConfig = homeLibs.shellSeed.mkSeedActivation {
    after = [
      "writeBoundary"
      "wahrweltV1ToV2End4AppSeed"
    ];
    dirs = [ kittyDir ];
    body = ''
      seed_if_missing "${kittyDir}/kitty.conf" ${./kitty.conf}
    '';
  };
}
