#!/usr/bin/env bash
# Link this repo's OpenCode commands into the global config directory, so a
# fresh machine only needs: clone sonder-skills to ~/.agents, run this script.
#
# Safe to re-run: an existing correct symlink is reported, never duplicated.
set -euo pipefail

repo=$(cd "$(dirname "$0")/.." && pwd)
dest="${XDG_CONFIG_HOME:-$HOME/.config}/opencode/commands"
mkdir -p "$dest"

shopt -s nullglob
count=0
for src in "$repo"/commands/*.md; do
  name=$(basename "$src")
  link="$dest/$name"

  if [ -L "$link" ] && [ "$(readlink -f "$link")" = "$(readlink -f "$src")" ]; then
    echo "ok      $name"
  else
    ln -sfn "$src" "$link"
    echo "linked  $name"
  fi
  count=$((count + 1))
done

echo "$count command(s) available in $dest"
