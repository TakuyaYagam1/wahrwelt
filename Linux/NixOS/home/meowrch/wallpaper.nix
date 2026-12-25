{ pkgs, packageSet }:

let
  # The upstream manager discovers the first awww PID on the machine. Use
  # a per-display namespace instead, including when switching to video.
  meowrchScripts = packageSet.meowrch-scripts.overrideAttrs (old: {
    postInstall = (old.postInstall or "") + ''
      cd "$out/bin/wallpaper"
      chmod u+w . backends common.sh backends/image.sh
      sed -i '/^wp_awww_running() {/,/^# Spawn a long-running renderer/d' common.sh
      cat >>common.sh <<'EOF'
      wp_stop_awww_daemon() {
          awww kill --namespace meowrch >/dev/null 2>&1 || true
      }

      wp_start_awww_daemon() {
          awww query --namespace meowrch >/dev/null 2>&1 && return 0
          awww-daemon --namespace meowrch --no-cache 9>&- >/dev/null 2>&1 &
          local pid=$! attempt
          for ((attempt=0; attempt<40; attempt++)); do
              awww query --namespace meowrch >/dev/null 2>&1 && return 0
              kill -0 "$pid" 2>/dev/null || return 1
              sleep 0.1
          done
          kill "$pid" 2>/dev/null || true
          return 1
      }
      EOF
      substituteInPlace backends/image.sh \
        --replace-fail 'awww img ' 'awww img --namespace meowrch '
      cd - >/dev/null
    '';
  });

  background = pkgs.writeShellApplication {
    name = "meowrch-background";
    runtimeInputs = [
      meowrchScripts
      pkgs.awww
      pkgs.jq
      pkgs.util-linux
      pkgs.coreutils
      pkgs.gawk
    ];
    text = ''
      case "$1" in
        restore)
          saved=$(meowrch-wallpaper current --json | jq -r '.source // empty') || saved=
          if [[ -e $saved ]]; then
            exec meowrch-wallpaper restore
          fi
          for image in "$HOME/Pictures/Wallpapers/1.jpg" "''${XDG_DATA_HOME:-$HOME/.local/share}/wallpapers/meowrch/1.png"; do
            if [[ -f $image ]]; then
              exec meowrch-wallpaper apply --kind image "$image"
            fi
          done
          exec meowrch-wallpaper random --kind image
          ;;
        stop)
          # Stop recorded live renderers without replacing them with a poster.
          # shellcheck source=/dev/null
          source ${meowrchScripts}/bin/wallpaper/common.sh
          wp_lock
          wp_stop_backend video
          wp_stop_backend engine
          wp_stop_awww_daemon
          ;;
        *) exit 2 ;;
      esac
    '';
  };
in
{
  inherit meowrchScripts background;
}
