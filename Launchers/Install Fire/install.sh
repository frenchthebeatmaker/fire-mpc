#!/bin/sh
# INSTALL FIRE: what happens when you press "Install Fire" in the MPC's menu.
#
# In short: this script copies two files from the card to the MPC's internal drive.
# The MPC only reads controller scripts from its internal drive, so the card alone is not enough.
#
# What it creates on the internal drive:
#
#   MPC Documents/               already there, never created by this script
#     Devices/                   created if it does not exist
#       FTB/                     created if it does not exist
#         ftbFire.ini            tells the MPC which controller this is for (the Akai Fire)
#         ftbFire.lua            the script itself: what each button, knob and pad does
#         just-installed.txt     temporary, deleted after 5 minutes (see step 5)
#
# What it creates on the card, next to this file:
#
#   install-log.txt              the result of each install, with the date
#
# It deletes nothing of yours, downloads nothing, changes no setting and does not restart the MPC.
# You can run it again at any time: it replaces the two files with the ones on the card.
#
# Technical note: the MPC runs this file as root (full rights), with a minimal shell (BusyBox sh).

# Safety: stop at the first error (-e), and treat an unknown variable as an error (-u)
set -eu

# ----- Settings -----------------------------------------------------------------------------------

# The folder this script is in, on the card. The MPC gives it; otherwise we work it out
here="${AZ0X_SCRIPT_SRCDIR:-$(cd "$(dirname "$0")" && pwd)}"

# The file where the result is written, on the card
log="$here/install-log.txt"

# Where the internal drive can be: /nvme on the Live III and XL, /media/acvs-content on the One+ and Key 37
drives="${INTERNAL_DRIVES:-/nvme /media/nvme /media/acvs-content}"

# ----- Two small tools used below -----------------------------------------------------------------

# say: writes a message, with the date, in install-log.txt.
# If the card is write-protected, the install carries on without the log
say() {
  echo "$1"
  echo "$(date '+%Y-%m-%d %H:%M:%S') $1" >>"$log" 2>/dev/null || true
}

# fail: writes what went wrong, then stops everything
fail() {
  say "FAILED: $1"
  exit 1
}

# ----- Step 1: find the internal drive ------------------------------------------------------------

# Try each possible place, and keep the first one that contains an "MPC Documents" folder
docs=""
for d in $drives; do
  if [ -d "$d/MPC Documents" ]; then
    docs="$d/MPC Documents"
    break
  fi
done

# Not found: stop here, nothing has been written to the MPC
[ -n "$docs" ] || fail "MPC Documents not found on the internal drive"

# ----- Step 2: create the folder ------------------------------------------------------------------

# Creates "Devices", then "FTB" inside it. Folders that already exist are left as they are
target="$docs/Devices/FTB"
mkdir -p "$target" || fail "cannot create $target"

# ----- Step 3: copy the two files -----------------------------------------------------------------

# Do the same thing for each of the two files
for f in ftbFire.ini ftbFire.lua; do
  # Check that the file is on the card
  [ -f "$here/$f" ] || fail "$f is missing from the launcher"

  # Copy it under a temporary name, ending in ".new"
  cp "$here/$f" "$target/$f.new" || fail "copying $f"

  # Compare the copy with the original: they must be identical
  cmp -s "$here/$f" "$target/$f.new" || fail "the copy of $f is different"

  # Give it its final name, replacing the previous version if there is one.
  # Doing this last means the MPC never sees a half-copied file
  mv "$target/$f.new" "$target/$f" || fail "putting $f in place"
done

# ----- Step 4: leave a note for the script --------------------------------------------------------

# A launcher cannot show anything on the MPC's screen, but the Fire script can.
# So we leave it a note, which contains only the time of the install. When the Fire script finds it,
# it shows "Fire script installed"
marker="$target/just-installed.txt"
echo "return \"$(date +%s)\"" >"$marker" || say "marker not written: no message on screen"

# Make sure everything is really written to the drive, not just waiting in memory
sync

# Write in the log that it worked
say "OK: Fire script installed in $target"

# ----- Step 5: delete the note after 5 minutes ----------------------------------------------------

# Otherwise, the message would come back every time the MPC starts.

# Leave the card's folder, so that the card can be removed during the wait
cd /

# Wait 5 minutes (300 seconds), then delete the note, and only the note.
# If you have installed again in the meantime, the note is a newer one: it is left alone, because the
# newer install deletes it itself
# shellcheck disable=SC2016 # these variables belong to the sh started here
exec sh -c 'sleep "$2"; [ "$(cat "$1" 2>/dev/null)" != "$3" ] || rm -f "$1"' \
  sh "$marker" "${MARKER_DELAY:-300}" "$(cat "$marker" 2>/dev/null)"
