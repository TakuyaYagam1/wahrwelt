{
  lib,
  python3Packages,
  fetchFromGitHub,
  pkg-config,
  gtk3,
  gtk4,
  gtk-layer-shell,
  libadwaita,
  gobject-introspection,
  wrapGAppsHook3,
  dart-sass,
  tesseract,
  gnome-bluetooth,
  upower,
  networkmanager,
  playerctl,
  fabric,
  libcvc,
  libgray,
  libdbusmenuGtk3,
  brightnessctl,
  adwaita-icon-theme,
  hicolor-icon-theme,
}:

python3Packages.buildPythonApplication rec {
  pname = "mewline";
  version = "2.0.0";
  pyproject = true;

  src = fetchFromGitHub {
    owner = "meowrch";
    repo = "mewline";
    rev = "v${version}";
    hash = "sha256-GJ9AUCO/RXIBIvYjJ2TypaU+twJQ8hSBlli5lgK756Y=";
  };

  patches = [
    ./patches/media-player.patch
    ./patches/keybinds.patch
  ];

  nativeBuildInputs = [
    python3Packages.setuptools
    # The v2.0.0 tag still declares 0.1.0 in pyproject.toml.
    python3Packages.pyprojectVersionPatchHook
    gobject-introspection
    wrapGAppsHook3
    pkg-config
  ];

  makeWrapperArgs = [
    "--prefix"
    "PATH"
    ":"
    "${lib.makeBinPath [
      dart-sass
      brightnessctl
    ]}"
    "--prefix"
    "XDG_DATA_DIRS"
    ":"
    "${adwaita-icon-theme}/share"
    "--prefix"
    "XDG_DATA_DIRS"
    ":"
    "${hicolor-icon-theme}/share"
  ];

  propagatedBuildInputs = with python3Packages; [
    fabric
    loguru
    dbus-python
    pillow
    psutil
    pydantic
    setproctitle
    pygobject3
    pycairo
    systemd-python
    pytesseract
    emoji
    xlib
    adwaita-icon-theme
    hicolor-icon-theme
  ];

  buildInputs = [
    gtk3
    gtk4
    gtk-layer-shell
    libadwaita
    dart-sass
    tesseract
    gnome-bluetooth
    upower
    networkmanager
    playerctl
    libcvc
    libgray
    libdbusmenuGtk3
    adwaita-icon-theme
    hicolor-icon-theme
  ];

  pythonRelaxDeps = true;
  pythonRemoveDeps = [
    "pkgconfig"
    "systemd"
  ];

  postPatch = ''
        cat >> pyproject.toml <<'EOF'

    [tool.setuptools.package-data]
    mewline = ["styles/**/*.scss", "styles/**/*.css"]
    EOF
        substituteInPlace src/mewline/constants.py \
          --replace 'THEME_STYLE = STYLES_FOLDER / "theme.scss"' \
            'THEME_STYLE = APP_CACHE_DIRECTORY / "theme.scss"'
  '';

  postInstall = ''
    site=$out/lib/python*/site-packages/mewline
    cp -a src/mewline/styles "$site/" 2>/dev/null || true
  '';

  doCheck = false;

  meta = with lib; {
    description = "Dynamic Island status bar for Wayland";
    homepage = "https://github.com/meowrch/mewline";
    license = licenses.mit;
    platforms = platforms.linux;
    mainProgram = "mewline";
  };
}
