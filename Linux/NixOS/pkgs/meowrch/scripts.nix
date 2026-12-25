{
  lib,
  stdenvNoCC,
  meowrchSource,
  python3,
  bash,
  coreutils,
  findutils,
  gawk,
  gnugrep,
  gnused,
  procps,
  systemd,
  brightnessctl,
  pamixer,
  playerctl,
  hyprland ? null,
  awww,
  rofi,
  wl-clipboard,
  cliphist,
  networkmanager,
  bluez,
  upower,
  dunst,
  util-linux,
  jq,
  imagemagick,
  curl,
  zenity,
  libnotify,
  bc,
  hyprpicker,
  hyprlock,
  wlr-randr,
  makeWrapper,
}:

let
  pythonWithPackages = python3.withPackages (
    ps: with ps; [
      psutil
      pyyaml
    ]
  );
  runtimeDependencies = [
    pythonWithPackages
    bash
    coreutils
    findutils
    gawk
    gnugrep
    gnused
    procps
    systemd
    brightnessctl
    pamixer
    playerctl
    awww
    rofi
    wl-clipboard
    cliphist
    networkmanager
    bluez
    upower
    dunst
    util-linux
    jq
    imagemagick
    curl
    zenity
    libnotify
    bc
    hyprpicker
    hyprlock
    wlr-randr
  ]
  ++ lib.optional (hyprland != null) hyprland;
in
stdenvNoCC.mkDerivation rec {
  pname = "meowrch-scripts";
  version = "1.0.0";

  src = meowrchSource;
  nativeBuildInputs = [ makeWrapper ];
  dontUnpack = true;
  dontBuild = true;
  dontConfigure = true;

  installPhase = ''
    runHook preInstall
    cd "$src/home/.local/bin"
    install -Dm755 -t "$out/bin" *.sh system-info.py meowrch-hyprbars meowrch-wallpaper
    install -Dm755 -t "$out/bin/rofi-menus" rofi-menus/*.sh
    install -Dm644 ../share/meowrch/assets/random.png "$out/share/meowrch/assets/random.png"
    # The wallpaper manager sources these files relative to its own location.
    cp -r wallpaper "$out/bin/"
    sed -i '1i#!${pythonWithPackages}/bin/python3' "$out/bin/system-info.py"
    sed -i '1i#!${bash}/bin/bash' "$out/bin/rofi-menus/rofimoji.sh"
    runtimePath="${lib.makeBinPath runtimeDependencies}"
    PATH="$runtimePath:$PATH" patchShebangs "$out/bin"
    for script in "$out"/bin/{*.sh,system-info.py,meowrch-*,rofi-menus/*.sh}; do
      wrapProgram "$script" --prefix PATH : "$runtimePath" --set XDG_BIN_HOME "$out/bin"
    done

    install -d $out/share/meowrch-scripts
    for script in $out/bin/*.sh; do
      [ -f "$script" ] || continue
      ln -s "$script" "$out/share/meowrch-scripts/$(basename "$script" .sh)"
    done
    ln -s "$out/bin/rofi-menus" "$out/share/meowrch-scripts/rofi-menus"
    runHook postInstall
  '';

  meta = with lib; {
    description = "Meowrch desktop scripts and Rofi menus";
    homepage = "https://github.com/Meowrch/meowrch";
    license = licenses.mit;
    platforms = platforms.linux;
  };
}
