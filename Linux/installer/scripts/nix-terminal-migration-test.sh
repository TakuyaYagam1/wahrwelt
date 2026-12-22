#!/usr/bin/env bash

set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
codex_tmp="${CODEX_TMP_DIR:-$HOME/.codex/.tmp}"
mkdir -p "$codex_tmp"
work="$(mktemp -d "$codex_tmp/terminal-migration.XXXXXX")"
trap 'rm -rf -- "$work"' EXIT

# shellcheck disable=SC2016
activation=$(WAHRWELT_NIXOS_DIR="$repo_root/Linux/NixOS" nix build \
    --no-link --no-write-lock-file --impure --print-out-paths --expr '
      let
        root = builtins.getEnv "WAHRWELT_NIXOS_DIR";
        localNixpkgs = builtins.getEnv "TERMINAL_TEST_NIXPKGS";
        pkgs = import (if localNixpkgs != "" then localNixpkgs else
          (builtins.getFlake ("path:" + root)).inputs.nixpkgs) {};
        lib = pkgs.lib // { hm.dag.entryAfter = _: body: body; };
        dotfiles = import (root + "/home/lib/dotfiles.nix") { inherit pkgs; };
        homeLibs = {
          inherit dotfiles;
          shellSeed = import (root + "/home/lib/shell-seed.nix") {
            inherit lib;
            dotfilesLib = dotfiles;
          };
          transparency = {
            vendorShell = 0.2;
            shell = 0.85;
            content = 0.15;
          };
        };
        caelestia = import (root + "/home/caelestia/default.nix") {
          inherit pkgs lib homeLibs;
          config.caelestiaShellSettings = (import (root + "/home/caelestia/general.nix") {}).caelestiaShellSettings;
        };
        noctalia = import (root + "/home/noctalia/default.nix") {
          inherit pkgs lib homeLibs;
          config.home.homeDirectory = "$HOME";
          inputs = {};
          options = {};
          wahrwelt.noctalia.version = "v4";
        };
      in pkgs.writeShellScript "terminal-migration-activation" (
        "set -eu\n" + caelestia.config.home.activation.caelestiaSeedShellJson
        + "\n" + noctalia.home.activation.content.noctaliaSeedConfig
      )
    ')

export HOME="$work/home" DRY_RUN_CMD=''
mkdir "$HOME"
caelestia="$HOME/.config/caelestia/shell.json"
noctalia="$HOME/.config/noctalia/settings.json"

"$activation"
jq -e '.general.apps.terminal == ["kitty"] and .general.apps.explorer == ["luciole"]' "$caelestia" >/dev/null
jq -e 'all(.templates.activeTemplates[]; .id != "foot")' "$noctalia" >/dev/null

jq '.custom = {"keep": true} | .appearance.transparency.enabled = false | .general.apps.terminal = ["foot"]' "$caelestia" > "$work/legacy"
chmod 0600 "$work/legacy"
mv "$work/legacy" "$caelestia"
jq '.general.apps.terminal = ["kitty"]' "$caelestia" > "$work/expected-caelestia"
jq '.templates.activeTemplates += [{"id":"foot","enabled":true},{"id":"custom","enabled":false}]' "$noctalia" > "$work/legacy"
mv "$work/legacy" "$noctalia"
jq '.templates.activeTemplates |= map(select(.id != "foot"))' "$noctalia" > "$work/expected-noctalia"

"$activation"
diff -u <(jq -S . "$work/expected-caelestia") <(jq -S . "$caelestia")
diff -u <(jq -S . "$work/expected-noctalia") <(jq -S . "$noctalia")
[[ $(stat -c %a "$caelestia") == 600 ]]

jq '.general.apps.terminal = ["wezterm", "start"]' "$caelestia" > "$work/custom"
cp "$work/custom" "$caelestia"
cp "$noctalia" "$work/noctalia"
"$activation"
cmp "$work/custom" "$caelestia"
cmp "$work/noctalia" "$noctalia"
printf 'OK: fresh terminal defaults, Foot upgrade, and unchanged custom settings\n'
