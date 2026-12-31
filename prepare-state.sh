#!/bin/sh
set -eu
umask 077

state_dir=$1
state_file=$state_dir/alarm.json
old_file=$HOME/.local/state/abu-alarm/alarm.json

mkdir -p -- "$state_dir"
if [ -e "$state_file" ] || [ -L "$state_file" ] || [ ! -f "$old_file" ]; then
  exit 0
fi

# Copy the old file before you make the new alarm file visible.
copy=$(mktemp -- "$state_dir/.alarm.XXXXXX")
trap 'rm -f -- "$copy"' EXIT
cat -- "$old_file" > "$copy"

# Keep the new file if another process made it during the copy.
if ! ln -T -- "$copy" "$state_file"; then
  [ -f "$state_file" ]
fi
