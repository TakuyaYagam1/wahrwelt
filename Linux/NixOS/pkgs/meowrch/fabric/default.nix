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
        sed -i -E 's/PyGObject==[0-9.]+/PyGObject/g; s/pygobject==[0-9.]+/pygobject/g' pyproject.toml
        python3 - <<'PY'
    import re
    from pathlib import Path
    path = Path('fabric/widgets/wayland.py')
    text = path.read_text()
    for enum in ('GtkLayerShell\\.Layer', 'GtkLayerShell\\.KeyboardMode', 'WaylandWindowExclusivity'):
        text = re.sub(r'@Property\\(\\s*' + enum + ',', '@Property(object,', text)
    text = re.sub(r'@Property\\(\\s*tuple\\[GtkLayerShell\\.Edge, \.\.\.\\]', '@Property(object', text)
    text = re.sub(r'\\s*default_value=GtkLayerShell\\.Layer\\.[A-Z_]+,?\\n', '\\n', text)
    text = re.sub(r'\\s*default_value=GtkLayerShell\\.KeyboardMode\\.[A-Z_]+,?\\n', '\\n', text)
    path.write_text(text)
    PY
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
