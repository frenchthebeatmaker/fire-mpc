#!/bin/sh
# MPC OS 3.11 launcher: removes the Fire controller script installed by "Install Fire".
#
# Only deletes ftbFire.ini, ftbFire.lua and the install marker, then the FTB and Devices folders if
# they are empty: scripts for other controllers are never touched. Safe to run more than once.
# The result is written to uninstall-log.txt, next to this script. BusyBox: no bash here.
set -eu

here="${AZ0X_SCRIPT_SRCDIR:-$(cd "$(dirname "$0")" && pwd)}"
log="$here/uninstall-log.txt"
# Known internal drives: Live III and XL (nvme), One+ and Key 37 (acvs-content)
drives="${INTERNAL_DRIVES:-/nvme /media/nvme /media/acvs-content}"

say() {
  echo "$1"
  echo "$(date '+%Y-%m-%d %H:%M:%S') $1" >>"$log" 2>/dev/null || true
}

removed=0
for d in $drives; do
  devices="$d/MPC Documents/Devices"
  for f in ftbFire.ini ftbFire.lua; do
    if [ -f "$devices/FTB/$f" ]; then
      rm -f "$devices/FTB/$f" || {
        say "FAILED: deleting $devices/FTB/$f"
        exit 1
      }
      removed=$((removed + 1))
    fi
  done
  # Install marker, if it is still there
  rm -f "$devices/FTB/just-installed.txt"
  # rmdir refuses to delete a folder that is not empty, which is the safeguard we want
  rmdir "$devices/FTB" 2>/dev/null || true
  rmdir "$devices" 2>/dev/null || true
done
sync
if [ "$removed" -gt 0 ]; then
  say "OK: Fire script removed ($removed files)"
else
  say "OK: nothing to remove"
fi
