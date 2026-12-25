{ pkgs }:

let
  call = path: pkgs.callPackage path { };
  meowrchThemes = call ./themes.nix;
  libcvc = call ./libcvc;
  libgray = call ./libgray;
  fabric = pkgs.callPackage ./fabric { inherit libcvc; };
  fabricCli = call ./fabric-cli;
  mewline = pkgs.callPackage ./mewline {
    inherit fabric libcvc libgray;
    libdbusmenuGtk3 = pkgs.libdbusmenu-gtk3;
  };
  pawlette = pkgs.callPackage ./pawlette { meowrch-themes = meowrchThemes; };
in
{
  inherit
    meowrchThemes
    libcvc
    libgray
    fabric
    fabricCli
    mewline
    pawlette
    ;
  meowrch-themes = meowrchThemes;
  fabric-cli = fabricCli;
  meowrch-scripts = call ./scripts.nix;
  meowrch-settings = call ./meowrch-settings.nix;
  meowrch-tools = call ./meowrch-tools.nix;
  hotkeyhub = call ./hotkeyhub;
}
