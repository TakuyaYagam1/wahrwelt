{ pkgs }:

let
  call = path: pkgs.callPackage path { };
  meowrchSource = pkgs.fetchFromGitHub {
    owner = "meowrch";
    repo = "meowrch";
    rev = "35a86641f3a298f2aeba6f786b83aa9d8f68d5fa";
    hash = "sha256-tsZzAblwgR3of3dWjk2M+xy4P1o+TWE2glc6biMkOng=";
  };
  meowrchThemes = pkgs.callPackage ./themes.nix { inherit meowrchSource; };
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
  meowrch-scripts = pkgs.callPackage ./scripts.nix { inherit meowrchSource; };
  meowrch-settings = call ./meowrch-settings.nix;
  meowrch-tools = call ./meowrch-tools.nix;
  hotkeyhub = call ./hotkeyhub;
}
