#!/usr/bin/env bash
set -euo pipefail

mode="hypr"
if [ "${1:-}" = "--quickshell" ]; then
  mode="quickshell"
  shift
fi

artifact="${1:-}"
if [ -z "$artifact" ] || [ ! -d "$artifact" ]; then
  printf 'usage: %s [--quickshell] END4_ARTIFACT\n' "$0" >&2
  exit 64
fi

if [ "$mode" = "hypr" ]; then
  for file in hyprland.lua hyprland/keybinds.lua wahrwelt/keybinds.lua hypridle.conf; do
    if [ ! -f "$artifact/$file" ]; then
      printf 'FAIL: realized End4 artifact is missing %s\n' "$file" >&2
      exit 1
    fi
  done
elif [ ! -f "$artifact/shell.qml" ] && [ ! -f "$artifact/ii/shell.qml" ]; then
  printf 'FAIL: realized End4 QuickShell artifact is missing shell.qml\n' >&2
  exit 1
fi

has_search_toggle_contract() {
  local keybinds="$1"

  if grep -Fq 'hl.dsp.global("quickshell:searchToggleRelease")' "$keybinds"; then
    return 0
  fi

  grep -Fq "local qsIpcCall = \"qs -c \$qsConfig ipc call\"" "$keybinds" &&
    grep -Fq 'local searchToggle = hl.dsp.exec_cmd(qsIpcCall .. " search toggle' "$keybinds" &&
    grep -F -A1 'hl.bind("SUPER + SUPER_L", searchToggle,' "$keybinds" |
    grep -Fq '{ release = true, description = "Shell: Toggle search" })' &&
    grep -Fq 'hl.bind("SUPER + SUPER_R", searchToggle, { release = true })' "$keybinds"
}

switchwall_has_supported_video_commands() {
  local switchwall="$1"
  local normalized_source
  local video_command_count flag_reference_line_count socket_reference_line_count
  local socket_dir_declaration_count socket_prefix_declaration_count socket_cleanup_count
  local legacy_restore legacy_runtime flagged_restore flagged_runtime ipc_restore ipc_runtime
  # shellcheck disable=SC2016
  legacy_restore='mpvpaper -o "$VIDEO_OPTS" "\$monitor" $escaped_video_path &'
  # shellcheck disable=SC2016
  legacy_runtime='mpvpaper -o "$VIDEO_OPTS" "$monitor" "$video_path" &'
  # shellcheck disable=SC2016
  flagged_restore='mpvpaper $MPVPAPER_FLAGS -o "$VIDEO_OPTS" "\$monitor" $escaped_video_path &'
  # shellcheck disable=SC2016
  flagged_runtime='mpvpaper $MPVPAPER_FLAGS -o "$VIDEO_OPTS" "$monitor" "$video_path" &'
  # shellcheck disable=SC2016
  ipc_restore='mpvpaper $MPVPAPER_FLAGS -o "$VIDEO_OPTS input-ipc-server=$MPV_SOCKET_PREFIX\$monitor.sock" "\$monitor" $escaped_video_path &'
  # shellcheck disable=SC2016
  ipc_runtime='mpvpaper $MPVPAPER_FLAGS -o "$VIDEO_OPTS input-ipc-server=$MPV_SOCKET_PREFIX$monitor.sock" "$monitor" "$video_path" &'

  normalized_source="$(sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//; /^mpvpaper[[:space:]]/s/[[:blank:]]+/ /g' "$switchwall")" || return 1
  video_command_count="$(grep -cE '^mpvpaper[[:space:]]' <<<"$normalized_source" || true)"
  [ "$video_command_count" -eq 2 ] || return 1

  flag_reference_line_count="$(grep -cF 'MPVPAPER_FLAGS' <<<"$normalized_source" || true)"
  if [ "$flag_reference_line_count" -eq 0 ]; then
    if grep -Fxq -- "$legacy_restore" <<<"$normalized_source" &&
      grep -Fxq -- "$legacy_runtime" <<<"$normalized_source" &&
      ! grep -qF 'MPV_SOCKET_' <<<"$normalized_source"; then
      return 0
    fi
    return 1
  fi

  if [ "$flag_reference_line_count" -eq 3 ] &&
    { grep -Fxq -- 'MPVPAPER_FLAGS="-p -a max"' <<<"$normalized_source" ||
      grep -Fxq -- "MPVPAPER_FLAGS='-p -a max'" <<<"$normalized_source"; }; then
    if grep -Fxq -- "$flagged_restore" <<<"$normalized_source" &&
      grep -Fxq -- "$flagged_runtime" <<<"$normalized_source" &&
      ! grep -qF 'MPV_SOCKET_' <<<"$normalized_source"; then
      return 0
    fi

    # shellcheck disable=SC2016
    socket_dir_declaration_count="$(grep -Fxc -- 'MPV_SOCKET_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"' <<<"$normalized_source" || true)"
    # shellcheck disable=SC2016
    socket_prefix_declaration_count="$(grep -Fxc -- 'MPV_SOCKET_PREFIX="$MPV_SOCKET_DIR/mpvpaper-"' <<<"$normalized_source" || true)"
    # shellcheck disable=SC2016
    socket_cleanup_count="$(grep -Fxc -- 'rm -f "$MPV_SOCKET_PREFIX"*.sock' <<<"$normalized_source" || true)"
    socket_reference_line_count="$(grep -cF 'MPV_SOCKET_' <<<"$normalized_source" || true)"
    if [ "$socket_dir_declaration_count" -eq 1 ] &&
      [ "$socket_prefix_declaration_count" -eq 1 ] &&
      [ "$socket_cleanup_count" -eq 2 ] &&
      [ "$socket_reference_line_count" -eq 6 ] &&
      grep -Fxq -- "$ipc_restore" <<<"$normalized_source" &&
      grep -Fxq -- "$ipc_runtime" <<<"$normalized_source"; then
      return 0
    fi
  fi

  return 1
}

check_live_wallpaper_contract() {
  local variant="$1"
  local root="$2"
  local service="$root/services/Wallpapers.qml"
  local selector="$root/modules/ii/wallpaperSelector/WallpaperSelectorContent.qml"
  local directory_item="$root/modules/ii/wallpaperSelector/WallpaperDirectoryItem.qml"
  local background="$root/modules/ii/background/Background.qml"
  local lock_screen="$root/modules/common/panels/lock/LockScreen.qml"
  local session="$root/modules/common/functions/Session.qml"
  local interface_config
  local lock_entry="$root/modules/ii/lock/Lock.qml"
  local ii_lock_surface="$root/modules/ii/lock/LockSurface.qml"
  local waffle_lock="$root/modules/waffle/lock/WaffleLock.qml"
  local abstract_widget="$root/modules/ii/background/widgets/AbstractBackgroundWidget.qml"
  local quick_config
  local -a image_fallback_files
  local config="$root/modules/common/Config.qml"
  local surface="$root/modules/ii/background/LiveWallpaperSurface.qml"
  local switchwall="$root/scripts/colors/switchwall.sh"
  local categorizer="$root/scripts/ai/gemini-categorize-wallpaper.sh"
  local media_index="$root/scripts/wallpapers/media-index.py"
  local first_frame="$root/scripts/wallpapers/first-frame-thumbnails.sh"
  local reconcile="$root/scripts/wallpapers/video-backend-reconcile.sh"
  local format

  if [ "$variant" = "Official" ]; then
    interface_config="$root/modules/settings/InterfaceConfig.qml"
  else
    interface_config="$root/modules/ii/settings/pages/InterfaceConfig.qml"
  fi

  # shellcheck disable=SC2016
  if grep -Fq '"${validateDirProc.nicePath}"' "$service" ||
    grep -Fq "'\${root.effectiveDirectory}'" "$service"; then
    printf 'FAIL: End4 %s wallpaper service interpolates user paths into bash -c: %s\n' \
      "$variant" "$service" >&2
    exit 1
  fi
  # shellcheck disable=SC2016
  for expected in \
    'end4-validate-directory' \
    'end4-thumbnail-generation' \
    '$1' \
    '$5'; do
    if ! grep -Fq "$expected" "$service"; then
      printf 'FAIL: End4 %s wallpaper service is missing safe argv anchor %s: %s\n' \
        "$variant" "$expected" "$service" >&2
      exit 1
    fi
  done

  for expected in \
    'orderFilePath' \
    'orderMap' \
    'saveCustomOrder' \
    'Config.setNestedValue' \
    'time_rev' \
    'name_rev' \
    'size_rev' \
    '"--sort"' \
    '"--custom-order"'; do
    if ! grep -Fq "$expected" "$service"; then
      printf 'FAIL: End4 %s pC sorting contract is missing %s: %s\n' \
        "$variant" "$expected" "$service" >&2
      exit 1
    fi
  done

  if [ ! -x "$reconcile" ]; then
    printf 'FAIL: End4 %s video backend reconciliation helper is missing: %s\n' \
      "$variant" "$reconcile" >&2
    exit 1
  fi
  # shellcheck disable=SC2016
  for expected in \
    'reconcileVideoScriptPath' \
    'reconcileVideoBackend' \
    'root.reconcileVideoBackend(true)' \
    'target: Config' \
    'onReadyChanged' \
    'Config.ready' \
    'Component.onCompleted' \
    'XDG_CONFIG_HOME' \
    '__restore_video_wallpaper.sh' \
    '"${BASH:-bash}" "$restore_script"'; do
    if ! grep -Fq "$expected" "$service" "$reconcile"; then
      printf 'FAIL: End4 %s video restart/hotplug reconciliation is missing %s\n' \
        "$variant" "$expected" >&2
      exit 1
    fi
  done

  for format in jpg jpeg png webp gif mp4 webm mkv mov avi; do
    if ! grep -Fq "\"$format\"" "$service"; then
      printf 'FAIL: End4 %s wallpaper contract is missing format %s: %s\n' \
        "$variant" "$format" "$service" >&2
      exit 1
    fi
  done

  for filter in Static Live All; do
    if ! grep -Fq "\"$filter\"" "$selector"; then
      printf 'FAIL: End4 %s wallpaper selector is missing %s filter: %s\n' \
        "$variant" "$filter" "$selector" >&2
      exit 1
    fi
  done

  for expected in \
    'Component.onCompleted: Qt.callLater(root.updateThumbnails)' \
    'onEffectiveDirectoryChanged' \
    'Wallpapers.generateThumbnail(thumbnailSizeName, Wallpapers.effectiveDirectory)'; do
    if ! grep -Fq "$expected" "$selector"; then
      printf 'FAIL: End4 %s wallpaper selector does not generate thumbnails for the active directory: missing %s in %s\n' \
        "$variant" "$expected" "$selector" >&2
      exit 1
    fi
  done

  for expected in \
    'media-index.py' \
    'first-frame-thumbnails.sh' \
    'animated_webp' \
    'content' \
    'function imageSourceFor(path)' \
    'setMediaFilter' \
    'wallpaperModel'; do
    if ! grep -Fq "$expected" "$service"; then
      printf 'FAIL: End4 %s wallpaper service is missing %s: %s\n' \
        "$variant" "$expected" "$service" >&2
      exit 1
    fi
  done

  if [ ! -x "$media_index" ] || [ ! -x "$first_frame" ] ||
    ! grep -Fq 'ANMF' "$media_index" ||
    ! grep -Fq 'VP8X' "$media_index"; then
    printf 'FAIL: End4 %s wallpaper service lacks content-based animated WebP classifier: %s\n' \
      "$variant" "$media_index" >&2
    exit 1
  fi

  for expected in \
    'import QtMultimedia' \
    'AnimatedImage' \
    'MediaPlayer' \
    'VideoOutput' \
    'videoPlayer.source = Qt.resolvedUrl(root.path)' \
    'videoPlayer.play()' \
    'loops: MediaPlayer.Infinite' \
    'muted: true' \
    'visible: root.active && root.mediaKind === "video" && !root.failed' \
    'stopLivePlayback' \
    'source = ""' \
    'root.mediaKind === "video"'; do
    if ! grep -Fq "$expected" "$surface"; then
      printf 'FAIL: End4 %s wallpaper renderer is missing %s: %s\n' \
        "$variant" "$expected" "$surface" >&2
      exit 1
    fi
  done

  if ! switchwall_has_supported_video_commands "$switchwall"; then
    printf 'FAIL: End4 %s existing video backend has unsupported or missing restore/runtime mpvpaper commands: %s\n' \
      "$variant" "$switchwall" >&2
    exit 1
  fi
  for expected in \
    'no-audio loop' \
    'panscan=1.0' \
    'kill_existing_mpvpaper' \
    'remove_restore'; do
    if ! grep -Fq "$expected" "$switchwall"; then
      printf 'FAIL: End4 %s existing video backend is missing %s: %s\n' \
        "$variant" "$expected" "$switchwall" >&2
      exit 1
    fi
  done
  for expected in \
    'RESTORE_SHELL=' \
    'printf -v escaped_video_path' \
    "\$escaped_video_path"; do
    if ! grep -Fq "$expected" "$switchwall"; then
      printf 'FAIL: End4 %s restore generator is missing safe video serialization anchor %s: %s\n' \
        "$variant" "$expected" "$switchwall" >&2
      exit 1
    fi
  done
  if ! grep -Fq 'active: !bgRoot.wallpaperSafetyTriggered && (!bgRoot.wallpaperIsVideo || GlobalStates.screenLocked)' "$background" ||
    ! grep -Fq 'visible: active && bgRoot.wallpaperIsLive' "$background" ||
    ! grep -Fq 'path: bgRoot.wallpaperSourcePath' "$background" ||
    ! grep -Fq '    z: 0' "$background"; then
    printf 'FAIL: End4 %s Hyprland background does not own live playback while locked: %s\n' \
      "$variant" "$background" >&2
    exit 1
  fi

  local lock_block lock_setting_block
  lock_block="$(sed -n '/    function lock() {/,/^    }/p' "$lock_screen")"
  if grep -Fq 'hyprlock' <<<"$lock_block" ||
    ! grep -Fq 'GlobalStates.screenLocked = true' <<<"$lock_block"; then
    printf 'FAIL: End4 %s does not always use its native lock screen: %s\n' \
      "$variant" "$lock_screen" >&2
    exit 1
  fi

  local lock_config="ii"
  if [ "$variant" = "pC" ]; then
    lock_config="end4-pC"
  fi
  if ! sed -n '/    function lock() {/,/^    }/p' "$session" |
    grep -Fq "[\"qs\", \"-c\", \"$lock_config\", \"ipc\", \"call\", \"lock\", \"activate\"]" ||
    sed -n '/    function lock() {/,/^    }/p' "$session" |
    grep -Fq 'loginctl'; then
    printf 'FAIL: End4 %s session menu bypasses the configured lock dispatcher: %s\n' \
      "$variant" "$session" >&2
    exit 1
  fi

  lock_setting_block="$(awk '
    /ConfigSwitch[[:space:]]*\{/ {
      if (in_block && found) exit
      in_block = 1
      found = 0
      block = $0 ORS
      next
    }
    in_block {
      block = block $0 ORS
      if (index($0, "Use QuickShell lock screen (fixed)") > 0) found = 1
    }
    END {
      if (found) printf "%s", block
    }
  ' "$interface_config")"
  if [ -z "$lock_setting_block" ] ||
    ! grep -Fq 'water_drop' <<<"$lock_setting_block" ||
    ! grep -Eq '^[[:space:]]*text:' <<<"$lock_setting_block" ||
    ! grep -Fq 'Use QuickShell lock screen (fixed)' <<<"$lock_setting_block" ||
    ! grep -Fq 'enabled: false' <<<"$lock_setting_block" ||
    ! grep -Fq 'checked: true' <<<"$lock_setting_block" ||
    grep -Fq 'Config.options.lock.useHyprlock' <<<"$lock_setting_block" ||
    grep -Fq 'onCheckedChanged' <<<"$lock_setting_block"; then
    printf 'FAIL: End4 %s lock selector is not visible but fixed to native QuickShell: %s\n' \
      "$variant" "$interface_config" >&2
    exit 1
  fi

  if [ -f "$waffle_lock" ]; then
    for expected in \
      'import qs.modules.ii.background' \
      'LiveWallpaperSurface' \
      'path: bg.wallpaperPath' \
      'visible: Wallpapers.isLivePath(bg.wallpaperPath)'; do
      if ! grep -Fq "$expected" "$waffle_lock"; then
        printf 'FAIL: End4 %s Waffle lock is missing live wallpaper contract %s: %s\n' \
          "$variant" "$expected" "$waffle_lock" >&2
        exit 1
      fi
    done
  fi

  if [ ! -f "$lock_entry" ] ||
    ! grep -Fq 'lockSurface: LockSurface' "$lock_entry"; then
    printf 'FAIL: End4 %s secure lock entry does not mount LockSurface: %s\n' \
      "$variant" "$lock_entry" >&2
    exit 1
  fi
  for expected in \
    'import qs.modules.ii.background' \
    'LiveWallpaperSurface' \
    'visible: !Wallpapers.isLivePath' \
    'visible: Wallpapers.isLivePath'; do
    if ! grep -Fq "$expected" "$ii_lock_surface"; then
      printf 'FAIL: End4 %s secure lock surface is missing direct wallpaper contract %s: %s\n' \
        "$variant" "$expected" "$ii_lock_surface" >&2
      exit 1
    fi
  done
  if ! grep -Eq 'source:.*(wallpaperPath|Config\.options\.background\.wallpaperPath)' "$ii_lock_surface" ||
    ! grep -Eq 'path:.*(wallpaperPath|Config\.options\.background\.wallpaperPath)' "$ii_lock_surface"; then
    printf 'FAIL: End4 %s secure lock surface does not bind static and live paths directly: %s\n' \
      "$variant" "$ii_lock_surface" >&2
    exit 1
  fi

  if [ "$variant" = "pC" ]; then
    for expected in \
      'import qs.modules.ii.background' \
      'LiveWallpaperSurface' \
      'path: niriBackground.wallpaperPath' \
      'visible: Wallpapers.isLivePath(niriBackground.wallpaperPath)'; do
      if ! grep -Fq "$expected" "$ii_lock_surface"; then
        printf 'FAIL: End4 %s niri lock is missing live wallpaper contract %s: %s\n' \
          "$variant" "$expected" "$ii_lock_surface" >&2
        exit 1
      fi
    done
    if ! sed -n '/id: lockBackgroundLoader/,/^    }/p' "$ii_lock_surface" |
      grep -Fq 'active: true' ||
      sed -n '/id: lockBackgroundLoader/,/^    }/p' "$ii_lock_surface" |
      grep -Fq 'active: WM.compositor === "niri"'; then
      printf 'FAIL: End4 %s secure lock wallpaper renderer is not always active: %s\n' \
        "$variant" "$ii_lock_surface" >&2
      exit 1
    fi
  fi

  if [ "$variant" = Official ]; then
    quick_config="$root/modules/settings/QuickConfig.qml"
    image_fallback_files=(
      "$quick_config"
      "$root/modules/waffle/background/WaffleBackground.qml"
      "$root/modules/waffle/polkit/WPolkitContent.qml"
      "$root/modules/waffle/taskView/TaskViewWorkspace.qml"
      "$abstract_widget"
    )
  else
    quick_config="$root/modules/ii/settings/pages/QuickConfig.qml"
    image_fallback_files=(
      "$quick_config"
      "$selector"
      "$root/modules/ii/background/NiriBackdrop.qml"
      "$root/modules/ii/overview/NiriOverview.qml"
      "$root/modules/ii/sidebarRight/SidebarRightContent.qml"
      "$root/modules/ii/background/widgets/usercard/UserCardWidget.qml"
      "$abstract_widget"
    )
  fi
  for image_file in "${image_fallback_files[@]}"; do
    if [ ! -f "$image_file" ] || ! grep -Fq 'Wallpapers.imageSourceFor' "$image_file"; then
      printf 'FAIL: End4 %s image-only wallpaper consumer lacks a live-media fallback: %s\n' \
        "$variant" "$image_file" >&2
      exit 1
    fi
  done
  if grep -Fq 'id: previousWallpaper' "$background" &&
    ! sed -n '/id: previousWallpaper/,/^            }/p' "$background" |
    grep -Fq 'visible: !bgRoot.videoRevealed'; then
    printf 'FAIL: End4 %s previous wallpaper keeps covering the live video layer: %s\n' \
      "$variant" "$background" >&2
    exit 1
  fi

  if grep -Fq 'property bool videoRevealed:' "$background"; then
    local startup_block wallpaper_change_block static_recovery_block
    startup_block="$(sed -n '/Component.onCompleted: {/,/^        }/p' "$background")"
    wallpaper_change_block="$(sed -n '/onWallpaperPathChanged: {/,/^        }/p' "$background")"

    for block in "$startup_block" "$wallpaper_change_block"; do
      for expected in \
        'if (Wallpapers.isVideoPath(bgRoot.wallpaperSourcePath))' \
        'previousWallpaper.source = ""' \
        'wallpaper.source = ""' \
        'bgRoot.videoRevealed = true'; do
        if ! grep -Fq "$expected" <<<"$block"; then
          printf 'FAIL: End4 %s video startup bypass is missing %s: %s\n' \
            "$variant" "$expected" "$background" >&2
          exit 1
        fi
      done
    done

    static_recovery_block="$(sed -n '/if (bgRoot.currentWallpaperSource === "") {/,/^            }/p' "$background")"
    for expected in \
      'wallpaper.source = wallpaperPath' \
      'previousWallpaper.source = wallpaperPath' \
      'bgRoot.currentWallpaperSource = wallpaperPath' \
      'bgRoot.transitionPending = false' \
      'bgRoot.transitionProgress = 1.0' \
      'return'; do
      if ! grep -Fq "$expected" <<<"$static_recovery_block"; then
        printf 'FAIL: End4 %s live-to-static recovery is missing %s: %s\n' \
          "$variant" "$expected" "$background" >&2
        exit 1
      fi
    done
  fi

  if [ "$variant" = Official ]; then
    for expected in \
      'End4 pC desktop widget compatibility fields.' \
      'property JsonObject calendar: JsonObject {' \
      'property JsonObject worldClock: JsonObject {' \
      'property JsonObject notes: JsonObject {' \
      'property JsonObject todo: JsonObject {' \
      'property JsonObject userCard: JsonObject {' \
      'property JsonObject images: JsonObject {' \
      'property JsonObject visualizer: JsonObject {' \
      'property JsonObject customImage: JsonObject {' \
      'property JsonObject resources: JsonObject {' \
      'property JsonObject timers: JsonObject {' \
      'property JsonObject media: JsonObject {'; do
      if ! grep -Fq "$expected" "$config"; then
        printf 'FAIL: End4 Official can erase pC desktop widget state because Config.qml lacks %s\n' \
          "$expected" >&2
        exit 1
      fi
    done
    if [ "$(grep -Fc 'property real z:' "$config")" -ne 13 ] ||
      ! grep -Fq 'property real z: -1000' "$config"; then
      printf 'FAIL: End4 Official does not preserve the complete pC desktop widget layer order\n' >&2
      exit 1
    fi
    if ! python3 - "$config" <<'PY'
from pathlib import Path
import sys

text = Path(sys.argv[1]).read_text()
raise SystemExit(0 if text.count("{") == text.count("}") else 1)
PY
    then
      printf 'FAIL: End4 Official widget compatibility replacement produced unbalanced Config.qml braces\n' >&2
      exit 1
    fi
  fi

  for expected in \
    'Quickshell.screens' \
    'Config.options.background.wallpaperPath' \
    'LiveWallpaperSurface'; do
    if ! grep -Fq "$expected" "$background"; then
      printf 'FAIL: End4 %s background is missing shared monitor playback contract %s: %s\n' \
        "$variant" "$expected" "$background" >&2
      exit 1
    fi
  done

  if ! grep -Fq 'ThumbnailImage' "$directory_item" ||
    ! grep -Fq 'generateThumbnail: false' "$directory_item"; then
    printf 'FAIL: End4 %s wallpaper grid does not use cached thumbnail-only tiles: %s\n' \
      "$variant" "$directory_item" >&2
    exit 1
  fi
  if grep -Fq 'MediaPlayer' "$directory_item"; then
    printf 'FAIL: End4 %s wallpaper grid attempts playback in a tile: %s\n' \
      "$variant" "$directory_item" >&2
    exit 1
  fi

  if ! grep -Fq 'source: root.mediaKind === "static" ? root.path : ""' "$surface" ||
    ! grep -Fq 'source: root.fallbackPath.length > 0 ? root.fallbackPath' "$surface" ||
    grep -Fq 'sourcePath: root.fallbackPath.length > 0 ? root.fallbackPath' "$surface"; then
    printf 'FAIL: End4 %s live renderer decodes media with the wrong image backend: %s\n' \
      "$variant" "$surface" >&2
    exit 1
  fi

  run_end4_safe_argv_simulation "$service"
  run_end4_metadata_filter_contract "$service"
  run_end4_media_sort_simulation "$media_index"
  run_end4_video_ai_source_simulation "$categorizer"
  run_end4_video_backend_simulation "$reconcile" "$switchwall"
}

run_end4_safe_argv_simulation() {
  local service="$1"
  local fixture marker dangerous result
  fixture="$(mktemp -d)"
  marker="$fixture/executed"
  dangerous="$fixture/space and 'single quote' \$(touch \"$marker\"); echo injected"

  # shellcheck disable=SC2016
  result="$(bash -c 'if [ -d "$1" ]; then printf dir; elif [ -f "$1" ]; then printf file; else printf invalid; fi' \
    end4-validate-directory "$dangerous")"
  if [ "$result" != invalid ] || [ -e "$marker" ]; then
    rm -rf -- "$fixture"
    printf 'FAIL: End4 argv simulation executed validate path: %s\n' "$service" >&2
    exit 1
  fi

  # shellcheck disable=SC2016
  result="$(bash -c 'printf "%s|%s|%s|%s|%s" "$1" "$2" "$3" "$4" "$5"' \
    end4-thumbnail-generation "$dangerous" normal "$dangerous" "$dangerous" "$dangerous")"
  if [ "$result" != "$dangerous|normal|$dangerous|$dangerous|$dangerous" ] || [ -e "$marker" ]; then
    rm -rf -- "$fixture"
    printf 'FAIL: End4 argv simulation executed thumbnail path: %s\n' "$service" >&2
    exit 1
  fi
  rm -rf -- "$fixture"
  printf 'OK End4 safe argv paths: %s\n' "$service"
}

run_end4_metadata_filter_contract() {
  local service="$1"
  local filter_block
  for expected in \
    'function mediaKindForEntry(entry)' \
    'entry.mediaKind' \
    'root.mediaKindForEntry(item)'; do
    if ! grep -Fq "$expected" "$service"; then
      printf 'FAIL: End4 metadata filter regression guard is missing %s: %s\n' \
        "$expected" "$service" >&2
      exit 1
    fi
  done
  filter_block="$(sed -n '/function matchesFilter(item)/,/^    }/p' "$service")"
  if ! grep -Fq 'const kind = root.mediaKindForEntry(item)' <<<"$filter_block" ||
    grep -Fq 'root.metadata' <<<"$filter_block"; then
    printf 'FAIL: End4 metadata filter still reads stale root.metadata: %s\n' "$service" >&2
    exit 1
  fi
  printf 'OK End4 metadata filter uses fresh index entries: %s\n' "$service"
}

run_end4_media_sort_simulation() {
  local media_index="$1"
  local fixture kind_fixture order_file custom_order mode expected actual
  fixture="$(mktemp -d)"
  kind_fixture="$fixture/content"
  order_file="$fixture/wallpaper_order.json"
  mkdir -p "$kind_fixture"
  printf 'RIFF\x1e\x00\x00\x00WEBPVP8X\x0a\x00\x00\x00\x02\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00' >"$kind_fixture/animated.webp"
  printf 'RIFF\x1e\x00\x00\x00WEBPVP8X\x0a\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00' >"$kind_fixture/static.webp"
  if [ "$($media_index --file "$kind_fixture/animated.webp" | jq -r '.mediaKind')" != animated_webp ] ||
    [ "$($media_index --file "$kind_fixture/static.webp" | jq -r '.mediaKind')" != static ]; then
    rm -rf -- "$fixture"
    printf 'FAIL: End4 WebP content classification did not preserve static versus animated media\n' >&2
    exit 1
  fi
  rm -rf -- "$kind_fixture"
  printf 'x' >"$fixture/wall 2.png"
  printf 'xx' >"$fixture/wall 1.png"
  printf 'xxx' >"$fixture/wall 10.png"
  touch -d '2020-01-01 00:00:00' "$fixture/wall 1.png"
  touch -d '2021-01-01 00:00:00' "$fixture/wall 2.png"
  touch -d '2022-01-01 00:00:00' "$fixture/wall 10.png"
  printf '%s\n' '{"'"$fixture"'":["wall 2.png","wall 1.png"]}' >"$order_file"

  for mode in time time_rev name name_rev size size_rev custom; do
    case "$mode" in
      time) expected='wall 10.png|wall 2.png|wall 1.png' ;;
      time_rev) expected='wall 1.png|wall 2.png|wall 10.png' ;;
      name) expected='wall 1.png|wall 2.png|wall 10.png' ;;
      name_rev) expected='wall 10.png|wall 2.png|wall 1.png' ;;
      size) expected='wall 10.png|wall 1.png|wall 2.png' ;;
      size_rev) expected='wall 2.png|wall 1.png|wall 10.png' ;;
      custom) expected='wall 2.png|wall 1.png|wall 10.png' ;;
    esac
    if [ "$mode" = custom ]; then
      custom_order="$(jq -c --arg directory "$fixture" '.[$directory]' "$order_file")"
      actual="$($media_index --directory "$fixture" --sort "$mode" --custom-order "$custom_order" | jq -r '[.[].fileName] | join("|")')"
    else
      actual="$($media_index --directory "$fixture" --sort "$mode" --custom-order '[]' | jq -r '[.[].fileName] | join("|")')"
    fi
    if [ "$actual" != "$expected" ]; then
      rm -rf -- "$fixture"
      printf 'FAIL: End4 media sort mode %s returned %s, expected %s\n' \
        "$mode" "$actual" "$expected" >&2
      exit 1
    fi
  done
  rm -rf -- "$fixture"
  printf 'OK End4 media sort modes and custom order: %s\n' "$media_index"
}

run_end4_video_ai_source_simulation() {
  local categorizer="$1"
  local fixture fakebin trace source output frame magick_input magick_output encoded_input expected_input
  fixture="$(mktemp -d)"
  fakebin="$fixture/bin"
  trace="$fixture/trace"
  source="$fixture/wallpaper.mp4"
  mkdir -p "$fakebin" "$fixture/runtime"
  printf 'video' >"$source"

  printf '#!%s\n' "$(command -v bash)" >"$fakebin/ffmpeg"
  cat >>"$fakebin/ffmpeg" <<'EOF'
set -euo pipefail
output="${!#}"
printf 'ffmpeg-source=%s\nffmpeg-output=%s\n' "$END4_TEST_SOURCE" "$output" >>"$END4_TEST_TRACE"
printf 'frame' >"$output"
EOF
  printf '#!%s\n' "$(command -v bash)" >"$fakebin/magick"
  cat >>"$fakebin/magick" <<'EOF'
set -euo pipefail
printf 'magick-input=%s\nmagick-output=%s\n' "$1" "${!#}" >>"$END4_TEST_TRACE"
printf 'resized' >"${!#}"
EOF
  printf '#!%s\n' "$(command -v bash)" >"$fakebin/secret-tool"
  cat >>"$fakebin/secret-tool" <<'EOF'
printf '%s\n' '{"apiKeys":{"gemini":"test"}}'
EOF
  printf '#!%s\n' "$(command -v bash)" >"$fakebin/base64"
  cat >>"$fakebin/base64" <<'EOF'
if [ "${1:-}" = "--version" ]; then
  printf '%s\n' 'base64 (GNU coreutils)'
else
  printf 'base64-input=%s\n' "${!#}" >>"$END4_TEST_TRACE"
  test -f "${!#}"
  printf '%s' 'ZnJhbWU='
fi
EOF
  printf '#!%s\n' "$(command -v bash)" >"$fakebin/curl"
  cat >>"$fakebin/curl" <<'EOF'
printf '%s\n' '{"candidates":[{"content":{"parts":[{"text":"anime"}]}}]}'
EOF
  chmod +x "$fakebin"/*

  output="$(PATH="$fakebin:$PATH" XDG_RUNTIME_DIR="$fixture/runtime" \
    END4_TEST_TRACE="$trace" END4_TEST_SOURCE="$source" \
    "$categorizer" "$source")"
  frame="$(sed -n 's/^ffmpeg-output=//p' "$trace")"
  magick_input="$(sed -n 's/^magick-input=//p' "$trace")"
  magick_output="$(sed -n 's/^magick-output=//p' "$trace")"
  encoded_input="$(sed -n 's/^base64-input=//p' "$trace")"
  expected_input="${magick_output:-$frame}"
  if [ "$output" != anime ] || [ -z "$frame" ] || [ "$frame" = "$source" ] ||
    [ "$encoded_input" != "$expected_input" ] ||
    { [ -n "$magick_input" ] && [ "$magick_input" != "$frame" ]; }; then
    rm -rf -- "$fixture"
    printf 'FAIL: End4 AI categorizer decoded a video as an image: %s\n' "$categorizer" >&2
    exit 1
  fi
  rm -rf -- "$fixture"
  printf 'OK End4 AI categorizer extracts one video frame: %s\n' "$categorizer"
}

run_end4_video_backend_simulation() {
  local reconcile="$1"
  local switchwall="$2"
  local fixture fakebin config_home runtime_dir restore_script generated_switchwall source_script_dir
  local log monitors marker scope_active dangerous_video
  local mpvpaper_arg_count option_index monitor_index video_path_index video_opts_arg monitor_arg video_path_arg
  local expected_video_opts
  local -a mpvpaper_args
  fixture="$(mktemp -d)"
  fakebin="$fixture/bin"
  config_home="$fixture/config"
  runtime_dir="$fixture/runtime"
  restore_script="$config_home/hypr/custom/scripts/__restore_video_wallpaper.sh"
  generated_switchwall="$fixture/scripts/colors/switchwall.sh"
  source_script_dir="$(CDPATH='' cd -- "$(dirname -- "$switchwall")" && pwd)"
  log="$fixture/backend.log"
  monitors="$fixture/monitors.json"
  marker="$fixture/command-substitution-ran"
  scope_active="$fixture/video-scope-active"
  dangerous_video="$fixture/space and 'single' \"double\" \$(touch \"\$END4_TEST_MARKER\"); echo injected.mp4"
  mkdir -p "$fakebin" "$runtime_dir" "$(dirname "$restore_script")" \
    "$config_home/illogical-impulse" "$fixture/scripts/colors" "$fixture/scripts/lib"
  : >"$dangerous_video"
  printf '%s\n' '[{"name":"eDP-1"}]' >"$monitors"
  jq -cn --arg path "$dangerous_video" '{background:{wallpaperPath:$path}}' \
    >"$config_home/illogical-impulse/config.json"
  # shellcheck disable=SC2016
  printf '%s\n' "#!${BASH}" 'printf "pkill:%s\n" "$*" >>"$END4_TEST_LOG"' >"$fakebin/pkill"
  # shellcheck disable=SC2016
  printf '%s\n' "#!${BASH}" 'cat "$END4_TEST_MONITORS"' >"$fakebin/hyprctl"
  # shellcheck disable=SC2016
  printf '%s\n' "#!${BASH}" \
    'printf "mpvpaper:%s\n" "$*" >>"$END4_TEST_LOG"' \
    'printf "mpvpaper-arg:%s\n" "$@" >>"$END4_TEST_LOG"' >"$fakebin/mpvpaper"
  # shellcheck disable=SC2016
  printf '%s\n' "#!${BASH}" 'exit 0' >"$fakebin/sleep"
  # shellcheck disable=SC2016
  printf '%s\n' "#!${BASH}" \
    'printf "systemd-run:%s\n" "$*" >>"$END4_TEST_LOG"' \
    ': >"$END4_TEST_SCOPE_ACTIVE"' \
    'while [ "$#" -gt 0 ]; do' \
    '  case "$1" in' \
    '    --user|--scope|--quiet|--collect|--) shift ;;' \
    '    --unit=*) shift ;;' \
    '    *) break ;;' \
    '  esac' \
    'done' \
    '"$@"' >"$fakebin/systemd-run"
  # shellcheck disable=SC2016
  printf '%s\n' "#!${BASH}" \
    'while [ "${1:-}" = --user ]; do shift; done' \
    'case "${1:-}" in' \
    '  is-active) [ -e "$END4_TEST_SCOPE_ACTIVE" ] ;;' \
    '  stop) rm -f -- "$END4_TEST_SCOPE_ACTIVE" ;;' \
    '  *) exit 1 ;;' \
    'esac' >"$fakebin/systemctl"
  # Drain stdout until the background mpvpaper stubs have closed it and logged their argv.
  # shellcheck disable=SC2016
  printf '%s\n' "#!${BASH}" \
    'printf "setsid:%s\n" "$*" >>"$END4_TEST_LOG"' \
    'if [ "${1:-}" = --fork ]; then shift; fi' \
    'set -o pipefail' \
    '"$@" | cat' >"$fakebin/setsid"
  cp "$switchwall" "$generated_switchwall"
  if [ -f "$source_script_dir/../lib/config.sh" ]; then
    cp "$source_script_dir/../lib/config.sh" "$fixture/scripts/lib/config.sh"
  fi
  chmod 0755 "$fakebin/pkill" "$fakebin/hyprctl" "$fakebin/mpvpaper" "$fakebin/sleep" \
    "$fakebin/systemd-run" "$fakebin/systemctl" "$fakebin/setsid" "$generated_switchwall"
  sed -i 's/^main "\$@"/# main "\$@"/' "$generated_switchwall"
  # shellcheck disable=SC2016
  XDG_CONFIG_HOME="$config_home" XDG_RUNTIME_DIR="$runtime_dir" HOME="$fixture/home" "$BASH" -e -c \
    'source "$1"; create_restore_script "$2"' \
    end4-generated-restore "$generated_switchwall" "$dangerous_video"
  if [ "$(head -n1 "$restore_script")" != "#!${BASH}" ] || [ -e "$marker" ]; then
    rm -rf -- "$fixture"
    printf 'FAIL: End4 generated restore script has an unsafe or non-store shell path\n' >&2
    exit 1
  fi

  PATH="$fakebin:$PATH" XDG_CONFIG_HOME="$config_home" XDG_RUNTIME_DIR="$runtime_dir" END4_TEST_LOG="$log" END4_TEST_MONITORS="$monitors" END4_TEST_MARKER="$marker" END4_TEST_SCOPE_ACTIVE="$scope_active" "$reconcile"
  mapfile -t mpvpaper_args < <(sed -n 's/^mpvpaper-arg://p' "$log")
  mpvpaper_arg_count="${#mpvpaper_args[@]}"
  expected_video_opts='no-audio loop hwdec=auto scale=bilinear interpolation=no video-sync=display-resample panscan=1.0 video-scale-x=1.0 video-scale-y=1.0 video-align-x=0.5 video-align-y=0.5 load-scripts=no'
  # shellcheck disable=SC2016
  if grep -Fq 'MPV_SOCKET_PREFIX="$MPV_SOCKET_DIR/mpvpaper-"' "$switchwall"; then
    expected_video_opts="$expected_video_opts input-ipc-server=$runtime_dir/mpvpaper-eDP-1.sock"
  fi
  if [ "$mpvpaper_arg_count" -eq 7 ]; then
    if [ "${mpvpaper_args[0]}" != '-p' ] ||
      [ "${mpvpaper_args[1]}" != '-a' ] ||
      [ "${mpvpaper_args[2]}" != 'max' ] ||
      [ "${mpvpaper_args[3]}" != '-o' ] ||
      ! grep -Fq 'mpvpaper:-p -a max -o no-audio loop' "$log"; then
      rm -rf -- "$fixture"
      printf 'FAIL: End4 video backend changed the optional mpvpaper flag argv\n' >&2
      exit 1
    fi
    option_index=4
    monitor_index=5
    video_path_index=6
  elif [ "$mpvpaper_arg_count" -eq 4 ]; then
    if [ "${mpvpaper_args[0]}" != '-o' ] ||
      ! grep -Fq 'mpvpaper:-o no-audio loop' "$log"; then
      rm -rf -- "$fixture"
      printf 'FAIL: End4 legacy video backend changed the mpvpaper option argv\n' >&2
      exit 1
    fi
    option_index=1
    monitor_index=2
    video_path_index=3
  else
    rm -rf -- "$fixture"
    printf 'FAIL: End4 mpvpaper received %s arguments, expected legacy or flagged argv\n' \
      "$mpvpaper_arg_count" >&2
    exit 1
  fi
  video_opts_arg="${mpvpaper_args[option_index]}"
  monitor_arg="${mpvpaper_args[monitor_index]}"
  video_path_arg="${mpvpaper_args[video_path_index]}"
  if [ -e "$marker" ] ||
    ! grep -Fq 'systemd-run:--user --scope --quiet --collect --unit=wahrwelt-video-wallpaper' "$log" ||
    ! grep -Fq 'setsid:--fork' "$log" ||
    [ "$video_opts_arg" != "$expected_video_opts" ] ||
    [ "$monitor_arg" != eDP-1 ] ||
    [ "$video_path_arg" != "$dangerous_video" ]; then
    rm -rf -- "$fixture"
    printf 'FAIL: End4 restore is not isolated from the shell-switch process lifetime\n' >&2
    exit 1
  fi
  before_mpvpaper="$(grep -Fc 'mpvpaper:' "$log" || true)"
  before_pkill="$(grep -Fc 'pkill:' "$log" || true)"
  PATH="$fakebin:$PATH" XDG_CONFIG_HOME="$config_home" XDG_RUNTIME_DIR="$runtime_dir" END4_TEST_LOG="$log" END4_TEST_MONITORS="$monitors" END4_TEST_MARKER="$marker" END4_TEST_SCOPE_ACTIVE="$scope_active" "$reconcile"
  after_mpvpaper="$(grep -Fc 'mpvpaper:' "$log" || true)"
  after_pkill="$(grep -Fc 'pkill:' "$log" || true)"
  if [ "$after_mpvpaper" -ne "$before_mpvpaper" ] ||
    [ "$after_pkill" -ne "$before_pkill" ]; then
    rm -rf -- "$fixture"
    printf 'FAIL: duplicate End4 startup reconciliation restarted the active video backend\n' >&2
    exit 1
  fi
  printf '%s\n' '[{"name":"eDP-1"},{"name":"HDMI-A-1"}]' >"$monitors"
  PATH="$fakebin:$PATH" XDG_CONFIG_HOME="$config_home" XDG_RUNTIME_DIR="$runtime_dir" END4_TEST_LOG="$log" END4_TEST_MONITORS="$monitors" END4_TEST_MARKER="$marker" END4_TEST_SCOPE_ACTIVE="$scope_active" "$reconcile" --force
  if [ "$(grep -Fc 'mpvpaper:' "$log")" -lt 3 ] ||
    [ "$(grep -Fc 'eDP-1' "$log")" -lt 2 ] ||
    [ "$(grep -Fc 'HDMI-A-1' "$log")" -lt 1 ]; then
    rm -rf -- "$fixture"
    printf 'FAIL: End4 video backend restart/hotplug reconciliation did not replay all monitors\n' >&2
    exit 1
  fi

  jq -cn --arg path "$fixture/static.png" '{background:{wallpaperPath:$path}}' \
    >"$config_home/illogical-impulse/config.json"
  before_mpvpaper="$(grep -Fc 'mpvpaper:' "$log" || true)"
  before_pkill="$(grep -Fc 'pkill:' "$log" || true)"
  PATH="$fakebin:$PATH" XDG_CONFIG_HOME="$config_home" XDG_RUNTIME_DIR="$runtime_dir" END4_TEST_LOG="$log" END4_TEST_MONITORS="$monitors" END4_TEST_MARKER="$marker" END4_TEST_SCOPE_ACTIVE="$scope_active" "$reconcile"
  after_mpvpaper="$(grep -Fc 'mpvpaper:' "$log" || true)"
  after_pkill="$(grep -Fc 'pkill:' "$log" || true)"
  if [ "$after_mpvpaper" -ne "$before_mpvpaper" ] ||
    [ "$after_pkill" -ne $((before_pkill + 1)) ]; then
    rm -rf -- "$fixture"
    printf 'FAIL: End4 static switch did not clean the existing video backend\n' >&2
    exit 1
  fi
  rm -rf -- "$fixture"
  printf 'OK End4 video backend restart/hotplug cleanup: %s\n' "$reconcile"
}

if [ "$mode" = "quickshell" ]; then
  if [ -f "$artifact/ii/services/Wallpapers.qml" ]; then
    check_live_wallpaper_contract Official "$artifact/ii"
  else
    check_live_wallpaper_contract pC "$artifact"
  fi
fi

tests_dir="$(CDPATH='' cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
python3 "$tests_dir/end4-artifact-lifecycle.py" "$artifact"
if [ -f "$artifact/ii/settings.qml" ] ||
  [ -f "$artifact/modules/ii/settings/Settings.qml" ] ||
  [ -f "$artifact/hyprland/variables.lua" ]; then
  python3 "$tests_dir/end4-native-settings.py" "$artifact"
fi

if [ "$mode" = "hypr" ]; then
  if ! grep -Fq '/scripts/close-active.sh' "$artifact/wahrwelt/keybinds.lua"; then
    printf 'FAIL: realized End4 artifact is missing the app-aware close binding\n' >&2
    exit 1
  fi

  if grep -R -Fq 'shell-common-rules.lua' "$artifact" ||
    grep -R -Fq 'require("shell-common-rules")' "$artifact"; then
    printf 'FAIL: realized End4 artifact loads shared rules directly\n' >&2
    exit 1
  fi

  if ! has_search_toggle_contract "$artifact/hyprland/keybinds.lua"; then
    printf 'FAIL: realized End4 artifact is missing the search toggle IPC contract\n' >&2
    exit 1
  fi

  for contract in \
    'quickshell:panelFamilyCycle' \
    'quickshell:sidebarRightToggle'; do
    if ! grep -Fq "$contract" "$artifact/hyprland/keybinds.lua"; then
      printf 'FAIL: realized End4 artifact is missing IPC contract %s\n' "$contract" >&2
      exit 1
    fi
  done
  if ! grep -Fq '/hypr/scripts/lock-active.sh' "$artifact/hypridle.conf"; then
    printf 'FAIL: realized End4 artifact is missing the managed lock contract\n' >&2
    exit 1
  fi
  if grep -Fq 'loginctl lock-session' "$artifact/hypridle.conf" ||
    grep -Fq 'loginctl lock-session' "$artifact/hyprland/keybinds.lua" ||
    ! grep -Fq '/hypr/scripts/lock-active.sh' "$artifact/hyprland/keybinds.lua"; then
    printf 'FAIL: realized End4 artifact can enter logind before the native lock dispatcher\n' >&2
    exit 1
  fi
fi

printf 'OK realized End4 %s artifact %s\n' "$mode" "$artifact"
