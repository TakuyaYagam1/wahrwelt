{
  lib,
  stdenvNoCC,
  fetchFromGitHub,
  meowrchSource,
  gtk3,
}:

let
  mochaTheme = fetchFromGitHub {
    owner = "meowrch";
    repo = "pawlette-catppuccin-mocha-theme";
    rev = "v1.7.4";
    hash = "sha256-rwElaZOH3gHQFtSiAegM5Yn/ShXBNCjAe/fBNyKcUkc=";
  };
  latteTheme = fetchFromGitHub {
    owner = "meowrch";
    repo = "pawlette-catppuccin-latte-theme";
    rev = "f1d1ded674d0513a5eebd56c7643a92adbbac2b9";
    hash = "sha256-pWiGaUrkLA/xKfb0nWw9qHQnbW7HGyA8s3caBpOfWXg=";
  };
in
stdenvNoCC.mkDerivation rec {
  pname = "meowrch-themes";
  version = "1.7.4";

  src = meowrchSource;
  nativeBuildInputs = [ gtk3 ];
  dontUnpack = true;
  dontBuild = true;
  dontConfigure = true;

  installPhase = ''
    runHook preInstall

    install -d $out/share/pawlette/catppuccin-mocha \
      $out/share/pawlette/catppuccin-latte \
      $out/share/wallpapers/meowrch
    cp -r --no-preserve=mode ${mochaTheme}/. $out/share/pawlette/catppuccin-mocha/
    cp -r --no-preserve=mode ${latteTheme}/. $out/share/pawlette/catppuccin-latte/

    cp -r --no-preserve=mode ${mochaTheme}/wallpapers/. $out/share/wallpapers/meowrch/
    cp -r --no-preserve=mode ${latteTheme}/wallpapers/. $out/share/wallpapers/meowrch/
    cp -r --update=none "$src/home/.local/share/wallpapers/." $out/share/wallpapers/meowrch/

    for flavor in catppuccin-mocha catppuccin-latte; do
      install -d $out/share/pawlette/$flavor/wallpapers
      find $out/share/wallpapers/meowrch -type f -exec ln -sf {} $out/share/pawlette/$flavor/wallpapers/ \;
    done

    for flavor in latte mocha; do
      install -d $out/share/themes/pawlette-catppuccin-$flavor
    done
    if [ -d ${latteTheme}/gtk-theme ]; then
      cp -a ${latteTheme}/gtk-theme/. $out/share/themes/pawlette-catppuccin-latte/
    fi
    if [ -d ${mochaTheme}/gtk-theme ]; then
      cp -a ${mochaTheme}/gtk-theme/. $out/share/themes/pawlette-catppuccin-mocha/
    fi

    if [ -d $out/share/pawlette/catppuccin-mocha/icons ]; then
      install -d $out/share/icons
      cp -a $out/share/pawlette/catppuccin-mocha/icons/. $out/share/icons/
      for iconDir in $out/share/icons/*/; do
        if [ -f "$iconDir/index.theme" ]; then
          gtk-update-icon-cache -f -t "$iconDir" 2>/dev/null || true
        fi
      done
    fi

    find $out/share/pawlette -type f -name '*.conf' -path '*/hypr/*' -exec \
      sed -i -e 's/border_size = [0-9]*/border_size = 0/' \
        -e 's/col\.active_border = .*/col.active_border = rgba(00000000)/' \
        -e 's/col\.inactive_border = .*/col.inactive_border = rgba(00000000)/' \
        -e 's/drop_shadow = yes/shadow { enabled = true }/g' \
        -e 's/drop_shadow = no/shadow { enabled = false }/g' \
        -e '/drop_shadow/d' {} +

    runHook postInstall
  '';

  meta = with lib; {
    description = "Meowrch wallpapers and Pawlette themes";
    homepage = "https://github.com/meowrch/meowrch";
    license = licenses.mit;
    platforms = platforms.linux;
  };
}
