#!/bin/sh
# MPC OS 3.11 launcher: copies the Fire controller script to the internal drive.
# The MPC only reads controller scripts from that drive, hence this button in the mode menu.
#
# The MPC runs this file with "sh", as root, so it also works from a drive mounted noexec.
# It only writes to "MPC Documents/Devices/FTB/". Safe to run more than once.
# The result is written to install-log.txt, next to this script. BusyBox: no bash here.
set -eu

here="${AZ0X_SCRIPT_SRCDIR:-$(cd "$(dirname "$0")" && pwd)}"
log="$here/install-log.txt"
# Known internal drives: Live III and XL (nvme), One+ and Key 37 (acvs-content)
drives="${INTERNAL_DRIVES:-/nvme /media/nvme /media/acvs-content}"

say() {
  echo "$1"
  echo "$(date '+%Y-%m-%d %H:%M:%S') $1" >>"$log" 2>/dev/null || true
}

fail() {
  say "FAILED: $1"
  exit 1
}

docs=""
for d in $drives; do
  if [ -d "$d/MPC Documents" ]; then
    docs="$d/MPC Documents"
    break
  fi
done
[ -n "$docs" ] || fail "MPC Documents not found on the internal drive"

target="$docs/Devices/FTB"
mkdir -p "$target" || fail "cannot create $target"
for f in ftbFire.ini ftbFire.lua; do
  [ -f "$here/$f" ] || fail "$f is missing from the launcher"
  # Copy next to the target, then rename: never a half-written script
  cp "$here/$f" "$target/$f.new" || fail "copying $f"
  cmp -s "$here/$f" "$target/$f.new" || fail "the copy of $f is different"
  mv "$target/$f.new" "$target/$f" || fail "putting $f in place"
done
# Marker read by ftbFire.lua, which then shows "Fire script installed". It is one line of Lua
# (the only way for the script to read a file) holding the time: a script that is already
# running uses it to notice an update
marker="$target/just-installed.txt"
echo "return \"$(date +%s)\"" >"$marker" || say "marker not written: no message on screen"
sync
say "OK: Fire script installed in $target"

# The Lua script cannot delete the marker, and the message would come back at every start-up:
# it is deleted here after 5 minutes, unless a newer install has replaced it.
# "cd /" and "exec" release the card, which can be removed in the meantime.
cd /
# shellcheck disable=SC2016 # these variables belong to the sh started here
exec sh -c 'sleep "$2"; [ "$(cat "$1" 2>/dev/null)" != "$3" ] || rm -f "$1"' \
  sh "$marker" "${MARKER_DELAY:-300}" "$(cat "$marker" 2>/dev/null)"
