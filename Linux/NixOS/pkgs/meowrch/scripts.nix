{
  lib,
  stdenvNoCC,
  fetchFromGitHub,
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

  src = fetchFromGitHub {
    owner = "Meowrch";
    repo = "meowrch";
    rev = "main";
    hash = "sha256-2CqwzWT9ijdVMIfog/aoUGf59b7blS2CtDPQzvbxLrM=";
  };

  nativeBuildInputs = [ makeWrapper ];
  dontBuild = true;
  dontConfigure = true;

  installPhase = ''
    runHook preInstall
    install -d $out/bin
    cp -a scripts/. $out/bin/
    find $out/bin -type f \( -name '*.sh' -o -name '*.py' \) -exec chmod +x {} +
    find $out/bin -maxdepth 1 -type f ! -name '*.*' -exec chmod +x {} +
    patchShebangs $out/bin
    runHook postInstall
  '';

  postInstall = ''
    runtimePath="${lib.makeBinPath runtimeDependencies}"
    while IFS= read -r -d "" script; do
      wrapProgram "$script" --prefix PATH : "$runtimePath"
    done < <(find "$out/bin" -type f \( -name '*.sh' -o -name '*.py' \) -print0)

    install -d $out/share/meowrch-scripts
    for script in $out/bin/*.sh; do
      [ -f "$script" ] || continue
      ln -s "$script" "$out/share/meowrch-scripts/$(basename "$script" .sh)"
    done
    if [ -d $out/bin/rofi-menus ]; then
      ln -s $out/bin/rofi-menus $out/share/meowrch-scripts/rofi-menus
    fi
  '';

  meta = with lib; {
    description = "Meowrch desktop scripts and Rofi menus";
    homepage = "https://github.com/Meowrch/meowrch";
    license = licenses.mit;
    platforms = platforms.linux;
  };
}
