{
  lib,
  python3Packages,
  fetchFromGitHub,
  gobject-introspection,
  pkg-config,
  gtk3,
  gtk4,
  gtk-layer-shell,
  libadwaita,
  cairo,
  wrapGAppsHook3,
  libcvc,
}:

python3Packages.buildPythonPackage rec {
  pname = "fabric";
  version = "0.0.2-unstable-2026-02-03";
  pyproject = true;

  src = fetchFromGitHub {
    owner = "Fabric-Development";
    repo = "fabric";
    rev = "fd2aabbd7e1859aa7c11c626a6c36a937aca736a";
    hash = "sha256-YVlwsUz4SLj8qYAb21ernT3lDB/piU1V6hTW/UjikWA=";
  };

  nativeBuildInputs = [
    python3Packages.setuptools
    gobject-introspection
    pkg-config
    wrapGAppsHook3
  ];

  postPatch = ''
    substituteInPlace pyproject.toml --replace-fail 'PyGObject==3.50.0' 'PyGObject'
    # Newer PyGObject needs object properties for these enum and tuple types.
    substituteInPlace fabric/widgets/wayland.py \
      --replace-fail $'@Property(\n        GtkLayerShell.Layer,' '@Property(object,' \
      --replace-fail $'@Property(\n        GtkLayerShell.KeyboardMode,' '@Property(object,' \
      --replace-fail '@Property(WaylandWindowExclusivity,' '@Property(object,' \
      --replace-fail '@Property(tuple[GtkLayerShell.Edge, ...],' '@Property(object,' \
      --replace-fail 'default_value=GtkLayerShell.Layer.TOP,' "" \
      --replace-fail 'default_value=GtkLayerShell.KeyboardMode.NONE,' ""
  '';

  propagatedBuildInputs = with python3Packages; [
    click
    loguru
    pycairo
    pygobject3
    psutil
  ];
  buildInputs = [
    gtk3
    gtk4
    gtk-layer-shell
    libadwaita
    cairo
    libcvc
  ];
  pythonImportsCheck = [ "fabric" ];
  doCheck = false;

  meta = with lib; {
    description = "Python framework for desktop widgets";
    homepage = "https://github.com/Fabric-Development/fabric";
    license = licenses.agpl3Only;
  };
}
