{
  lib,
  stdenvNoCC,
  fetchFromGitHub,
  makeWrapper,
  bash,
  coreutils,
  curl,
  jq,
  python3,
  gamemode,
}:

stdenvNoCC.mkDerivation rec {
  pname = "meowrch-tools";
  version = "3.1.1";

  src = fetchFromGitHub {
    owner = "meowrch";
    repo = "meowrch-tools";
    rev = "v${version}";
    hash = "sha256-KQUY/fN2v6h6Qm1B2WMOwx+jlhDz200aOjtByByqJjg=";
  };

  nativeBuildInputs = [ makeWrapper ];
  dontBuild = true;
  dontConfigure = true;

  installPhase = ''
    runHook preInstall
    cp -a usr $out
    for directory in $out/bin/core $out/bin/wrappers $out/bin/gaming; do
      if [ -d "$directory" ]; then
        mv "$directory"/* $out/bin/ 2>/dev/null || true
        rmdir "$directory"
      fi
    done
    find $out/bin -type f -exec chmod +x {} +
    for script in $out/bin/*; do
      [ -f "$script" ] || continue
      if head -n 1 "$script" | grep -Eq 'bash|sh'; then
        wrapProgram "$script" --prefix PATH : '${
          lib.makeBinPath [
            bash
            coreutils
            curl
            jq
            python3
            gamemode
          ]
        }'
      fi
    done
    runHook postInstall
  '';

  meta = with lib; {
    description = "Meowrch gaming and utility tools";
    homepage = "https://github.com/meowrch/meowrch-tools";
    license = licenses.mit;
    platforms = platforms.linux;
  };
}
