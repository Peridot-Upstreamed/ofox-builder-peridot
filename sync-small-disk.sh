#!/bin/bash
# Syncs the official OrangeFox 16.0 manifest (same init and sync options as
# OrangeFox's orangefox_sync.sh) in batches, and deletes the packed git data of
# each batch after checkout, so that the source fits on a small runner disk.
set -euo pipefail
DEST=$1; PINS=$2
mkdir -p "$DEST"; cd "$DEST"
df -h /
repo init --depth=1 -u https://gitlab.com/OrangeFox/Manifest.git -b fox_16.0 </dev/null
repo list -a -p > /tmp/all
test "$(wc -l < /tmp/all)" -gt 300
# The build reads the git history of these
KEEP='^(bootable/recovery|vendor/recovery)$'

sync_batch() {
  local try
  for try in 1 2 3; do
    repo sync -c -j4 --no-clone-bundle --no-tags "$@" </dev/null && break
    [ "$try" = 3 ] && return 1
    sleep 15
  done
  local p
  for p in "$@"; do
    echo "$p $(git -C "$p" rev-parse HEAD)" >> "$PINS"
    [[ "$p" =~ $KEEP ]] || rm -rf "$(readlink -f ".repo/projects/$p.git/objects")"/pack/*
  done
  echo "=== $(wc -l < "$PINS") of $(wc -l < /tmp/all) projects, $(df -h --output=avail / | tail -1) free"
}

: > "$PINS"
# Prebuilts are large, so they go one at a time
while read -r p; do sync_batch "$p"; done < <(grep '^prebuilts/' /tmp/all)
grep -v '^prebuilts/' /tmp/all > /tmp/rest
split -l 25 /tmp/rest /tmp/batch.
for f in /tmp/batch.*; do mapfile -t b < "$f"; sync_batch "${b[@]}"; done
test "$(wc -l < "$PINS")" = "$(wc -l < /tmp/all)"
echo "Largest folders:"; du -xsm prebuilts/*/ prebuilts/clang/host/linux-x86/*/ external cts frameworks 2>/dev/null | sort -rn | head -25
