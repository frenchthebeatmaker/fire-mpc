#!/bin/sh
# UNINSTALL FIRE: what happens when you press "Uninstall Fire" in the MPC's menu.
#
# In short: this script deletes what "Install Fire" put on the MPC's internal drive.
#
# What it deletes, in "MPC Documents/Devices/" on the internal drive:
#
#   FTB/ftbFire.ini
#   FTB/ftbFire.lua
#   FTB/just-installed.txt       the temporary note, if it is still there
#   FTB/                         only if the folder is now empty
#   Devices/                     only if the folder is now empty
#
# What it creates on the card, next to this file:
#
#   uninstall-log.txt            the result of each uninstall, with the date
#
# Scripts for other controllers, projects and samples are never touched. It does not restart the MPC.
# You can run it again at any time: if there is nothing left to delete, it does nothing.
#
# Technical note: the MPC runs this file as root (full rights), with a minimal shell (BusyBox sh).

# Safety: stop at the first error (-e), and treat an unknown variable as an error (-u)
set -eu

# ----- Settings -----------------------------------------------------------------------------------

# The folder this script is in, on the card. The MPC gives it; otherwise we work it out
here="${AZ0X_SCRIPT_SRCDIR:-$(cd "$(dirname "$0")" && pwd)}"

# The file where the result is written, on the card
log="$here/uninstall-log.txt"

# Where the internal drive can be: /nvme on the Live III and XL, /media/acvs-content on the One+ and Key 37
drives="${INTERNAL_DRIVES:-/nvme /media/nvme /media/acvs-content}"

# say: writes a message, with the date, in uninstall-log.txt.
# If the card is write-protected, the uninstall carries on without the log
say() {
  echo "$1"
  echo "$(date '+%Y-%m-%d %H:%M:%S') $1" >>"$log" 2>/dev/null || true
}

# ----- Delete the files ---------------------------------------------------------------------------

# Counts the files deleted, for the message at the end
removed=0

# Look in each place where the internal drive can be
for d in $drives; do
  devices="$d/MPC Documents/Devices"

  # Delete the two files, by their exact names, if they are there
  for f in ftbFire.ini ftbFire.lua; do
    if [ -f "$devices/FTB/$f" ]; then
      rm -f "$devices/FTB/$f" || {
        say "FAILED: deleting $devices/FTB/$f"
        exit 1
      }
      removed=$((removed + 1))
    fi
  done

  # Delete the temporary note left by the install, if it is still there
  rm -f "$devices/FTB/just-installed.txt"

  # Delete the two folders, only if they are empty. This is a safeguard: "rmdir" refuses to delete a
  # folder that still contains something, so your other scripts are safe
  rmdir "$devices/FTB" 2>/dev/null || true
  rmdir "$devices" 2>/dev/null || true
done

# Make sure the changes are really written to the drive, not just waiting in memory
sync

# ----- Write the result in the log ----------------------------------------------------------------

if [ "$removed" -gt 0 ]; then
  say "OK: Fire script removed ($removed files)"
else
  say "OK: nothing to remove"
fi
