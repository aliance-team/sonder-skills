#!/usr/bin/env bash
# Install this repo's OpenCode commands into the global config directory, so a
# fresh machine only needs: clone sonder-skills to ~/.agents, run this script.
#
# Commands are COPIED, not symlinked: OpenCode's command discovery reads the
# configured directories and does not pick up a symlinked *.md in practice, so a
# symlinked command silently never appears in the / menu.
#
# Safe to re-run: an up-to-date copy is reported and left alone.
set -euo pipefail

repo=$(cd "$(dirname "$0")/.." && pwd)
dest="${XDG_CONFIG_HOME:-$HOME/.config}/opencode/commands"
mkdir -p "$dest"

shopt -s nullglob
count=0
for src in "$repo"/commands/*.md; do
  name=$(basename "$src")
  link="$dest/$name"

  if [ -f "$link" ] && [ ! -L "$link" ] && cmp -s "$src" "$link"; then
    echo "ok      $name"
  else
    # Drop a stale copy or a legacy symlink before writing the real file.
    rm -f "$link"
    cp "$src" "$link"
    echo "copied  $name"
  fi
  count=$((count + 1))
done

echo "$count command(s) available in $dest"
