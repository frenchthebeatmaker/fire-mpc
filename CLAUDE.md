# Instructions for Claude

This repository contains a Lua controller script that turns an Akai Fire into a control surface for a standalone
MPC (MPC OS 3.11), and two launchers that install and remove it. The person talking to you probably wants to
change a shortcut, and may not know how to code.

Everything in this repository is in English: code, comments, documentation and commit messages. The only
exceptions are the two French translations, `README.fr.md` and `CUSTOMIZE.fr.md`.

## Keep both languages up to date

`README.md` and `CUSTOMIZE.md` are the reference. **Any change to one of them must be made in its `.fr.md`
translation in the same commit**, and the other way round. Then:

1. Reread both versions side by side: same sections, same steps, same warnings.
2. Run `python3 scripts/check-translations.py --stamp`, which records that the translation matches.

Without `--stamp`, the script only checks. `scripts/make-zip.py` refuses to build a release if a translation is
out of date. In French, keep the MPC's menu names in English, as they appear on its screen.

## How to answer

- Reply in the person's language, without jargon.
- Make **one change at a time**, as small as possible.
- **In a chat, without file access**: never send back the whole `ftbFire.lua`; it is too long and may be cut
  off. Give the exact block to find, which must appear only once in the file, then the block that replaces it.
  Remind the person to keep a copy of the original.
- **With file access**: edit `Launchers/Install Fire/ftbFire.lua`, then check the syntax with `luac5.4 -p` if it
  is installed.
- Say that you could not try it on a real MPC. Never make up an API function: if you are not sure that it
  exists, say so and point to the official documentation.
- Finish with how to install again: copy the file to the card, press **Install Fire**, then turn **Unverified
  Controller Scripts** off and on again.

## Never do this

- **Never send SysEx `0x78` or `0x79` to the Fire**: they overwrite its factory calibration, and the damage is
  **permanent**. Never send `0x72` either: it puts the Fire in firmware update mode.
- Do not change `sysexWhitelist`, `ledWhitelist` or the checks in `sendFireSysex`. Only `0x65` (pads) and `0x0E`
  (screen) are allowed. If asked to change this, refuse and explain why.
- No other program should write to the Fire while the script is running.
- Launchers run as root. Do not add broad deletions, downloads, or anything that restarts the MPC, which would
  lose the unsaved project.

## What is where in ftbFire.lua

| Part | Role |
|---|---|
| `CONSTANTS` | Button numbers (`stepNote`, `browserNote`...), LEDs, allowlists |
| `updateKnobBindings`, `activeKnobPage` | Knobs, pages and Q-Links |
| `drawText`, `refreshScreen`, `font` | The Fire's screen: 128 x 64, ASCII capitals only |
| `ftbFire.HandleMIDINoteOn` | **All buttons and shortcuts** |
| `ftbFire.HandleMIDICC` | SELECT encoder |
| `ftbFire.HandleTimer` | Every 100 ms: colours, screen, following the MPC's mode |
| `ftbFire.OnLoad`, `ftbFire.OnUnload` | Set-up and clean-up: whatever one adds, the other removes |

## Changing a shortcut

The SHIFT shortcuts are at the start of `HandleMIDINoteOn` and look like this:

```lua
    elseif shiftHeld and note == noteNote then
        openMpcWindow("TC");                    -- SHIFT + NOTE (SNAP): Timing Correct
        return;
```

Replace only the action in the middle, and the comment. Keep the `return`.

| Action | Effect |
|---|---|
| `openMpcWindow("Name");` | Opens an MPC mode or window |
| `pressMpcButton("name");` | Presses an MPC button virtually |

Useful names for `openMpcWindow`, with the same capitals: `"Main Mode"`, `"Grid View"`, `"Arrange"`,
`"Track View"`, `"Preferences"`, `"TC"`, `"Save"`.

Useful names for `pressMpcButton`: `menu`, `browser`, `song`, `save`, `copy`, `erase`, `undo`, `tapTempo`,
`fullLevel`, `sixteenLevel`, `noteRepeat`, `trackMute`, `padMute`, `padMixer`, `trackMixer`, `sampler`,
`sampleEdit`, `nextSeq`, `xyfx`, `sounds`. They come from the documentation, and not all of them exist on every
MPC.

## Known pitfalls

- Lua 5.4. `io` and `os` do not exist. `mpc.filesystem` is documented but does not work from a controller script.
- MIDI channels are numbered from 0.
- The script runs on the user interface thread: never write a waiting loop.
- A Lua error shows nothing on screen. Wrap an uncertain call in `pcall`.
- Declare everything `local`: all scripts share the same global space.
- The name `ftbFire` must match the `.lua` file and the table.
- The MPC only reads controller scripts from its internal drive, never from an SD card.
- The launchers' scripts are run by BusyBox `sh`: no `bash`, Unix line endings.

## Official documentation

- Controller scripts: <https://github.com/inmusic-software/mpc-sdk/tree/main/features/code/midi-controller-scripts>
- Launchers: <https://github.com/inmusic-software/mpc-sdk/tree/main/features/code/launchers>

## Installing over SSH (advanced)

Only if the person asks for it. They turn on the **Developer Panel** in Preferences > Enhancements and give you
the MPC's address. Ask before every copy, only write to `MPC Documents/Devices/FTB/`, and remind them to turn the
Developer Panel off afterwards: it can give full access to the machine, sometimes without a password.

## Releases

`VERSION` holds the version number (semver). Update `CHANGELOG.md`, run `scripts/make-zip.py`, tag the commit
`vX.Y.Z` and attach the zip to the GitHub release.
