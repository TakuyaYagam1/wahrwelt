# shellcheck shell=bash
config=${XDG_CONFIG_HOME:-$HOME/.config}
theme=${1:-}
if [[ -z $theme ]]; then
  theme=$(
    for dir in "$MEOWRCH_THEMES"/*; do
      printf '%s\0icon\x1f%s/logo.png\n' "${dir##*/}" "$dir"
    done | rofi -dmenu -i -no-custom -p Theme -theme "$config/rofi/selecting.rasi"
  ) || exit 0
fi

# Pawlette's normal set-theme also replaces unrelated applications' dotfiles.
[[ $theme =~ ^[[:alnum:]_-]+$ && -f $config/mewline/themes/pawlette-$theme.scss ]] || exit 1
settings=$config/mewline/config.json
palette=$config/meowrch/palette.rasi
tmp=$(mktemp "$settings.XXXXXX")
trap 'rm -f -- "$tmp"' EXIT
jq --arg name "pawlette-$theme" '.theme.name = $name' "$settings" >"$tmp"
install -m 600 "$MEOWRCH_THEMES/$theme/configs/rofi/theme.rasi" "$palette"
mv -fT -- "$tmp" "$settings"
