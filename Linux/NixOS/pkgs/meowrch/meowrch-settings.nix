{
  lib,
  stdenvNoCC,
  fetchFromGitHub,
  bash,
  hdparm,
}:

stdenvNoCC.mkDerivation rec {
  pname = "meowrch-settings";
  version = "3.1.3";

  src = fetchFromGitHub {
    owner = "meowrch";
    repo = "meowrch-settings";
    rev = "v${version}";
    hash = "sha256-E7yfqOCTrEMgFgG8G0460hjwEuJaaD0qoUzXS/nT7Cw=";
  };

  nativeBuildInputs = [
    bash
    hdparm
  ];
  dontBuild = true;

  installPhase = ''
    runHook preInstall
    install -d $out/lib/udev/rules.d $out/lib/sysctl.d
    find . -name '*.rules' -exec cp {} $out/lib/udev/rules.d/ \;
    find . -name '*.conf' -exec cp {} $out/lib/sysctl.d/ \;
    for rule in $out/lib/udev/rules.d/*.rules; do
      [ -f "$rule" ] || continue
      substituteInPlace "$rule" \
        --replace '/usr/bin/bash' '${bash}/bin/bash' \
        --replace '/bin/sh' '${bash}/bin/sh' \
        --replace '/usr/bin/hdparm' '${hdparm}/bin/hdparm'
    done
    runHook postInstall
  '';

  meta = with lib; {
    description = "Meowrch system optimization settings";
    homepage = "https://github.com/meowrch/meowrch-settings";
    license = licenses.mit;
    platforms = platforms.linux;
  };
}
