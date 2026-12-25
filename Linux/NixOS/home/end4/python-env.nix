{ pkgs }:

pkgs.python3.withPackages (ps: [
  ps.build
  ps.cffi
  ps.click
  ps."dbus-python"
  (ps."kde-material-you-colors" or pkgs.kde-material-you-colors)
  ps.libsass
  ps.loguru
  # wheel 0.48 imports packaging when pythonRelaxDeps repacks the wheel.
  (ps.material-color-utilities.overridePythonAttrs (old: {
    nativeBuildInputs = (old.nativeBuildInputs or [ ]) ++ [ ps.packaging ];
  }))
  ps.materialyoucolor
  ps.numpy
  ps.pillow
  ps.psutil
  ps.pycairo
  ps.pygobject3
  ps.pywayland
  ps.setproctitle
  ps."setuptools-scm"
  ps.tqdm
  ps.wheel
  ps."pyproject-hooks"
  ps.opencv4
])
