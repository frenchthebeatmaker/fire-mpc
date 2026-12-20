# Akai Fire for MPC

🇬🇧 **English** | 🇫🇷 [Français](README.fr.md)

Turn an **Akai Fire** into a control surface for a **standalone MPC** running **MPC OS 3.11**: transport,
coloured pads, Q-Links, Step Sequencer and clip launcher. You install it with an SD card and a button in the
MPC's menu.

## Read this before installing

- **Installing writes to your MPC's internal storage.** Back up your projects first.
- **You install this at your own risk.** It comes with no warranty, and the author is not liable for any
  damage. It relies on beta features of the MPC, which inMusic neither tests nor supports for third-party
  scripts.
- **Never run a launcher if you don't know where it comes from.** A launcher has full rights over the machine:
  it can delete your projects or stop the MPC from starting. That applies to this one too. The scripts are
  short: read them, or have someone read them for you.
- **This is not a maintained product.** I am sharing it to show what is possible. Feel free to fork it, change
  it or open a pull request, but I make no promise to reply, fix or update anything.

Independent project, not affiliated with Akai Professional or inMusic.

## Supported machines

| Machine | Status |
|---|---|
| MPC Live III | Tested |
| MPC One+ | Installation tested, features still to be checked with this version |
| MPC XL | Main features tested, installation from a card not tested |
| Other MPCs running 3.11 | Not tested |
| Force | Not supported by the installer |

## Install

1. Download the zip of the latest version from **Releases** and unzip it.
2. Copy the `Launchers` folder to the **root** of an SD card or USB drive, and insert it in the MPC.
3. On the MPC, go to **MENU > Preferences > Enhancements**. Turn on **Enable Enhancements** and leave
   **Launchers** ticked.
4. Save your project and connect the Fire over USB.
5. Open **MENU**, go to the last page and press **Install Fire**. Nothing shows on screen: this is normal.
6. Go back to **MENU > Preferences > Enhancements** and turn on **Unverified Controller Scripts**. If it was
   already on, turn it off, then on again.
7. **Fire script installed** appears: you are ready to play. You can remove the card.

If nothing happens, open `install-log.txt` in `Launchers/Install Fire` on the card: it says whether the copy
worked.

## What gets created on your MPC

**Install Fire** copies two files to the MPC's **internal drive**, in `MPC Documents/Devices/FTB`:

```text
MPC Documents/                   already on your MPC
└── Devices/                     created if it does not exist
    └── FTB/                     created if it does not exist
        ├── ftbFire.ini          tells the MPC which controller this is for (the Akai Fire)
        ├── ftbFire.lua          the script: what each button, knob and pad does
        └── just-installed.txt   temporary: triggers the "Fire script installed" message
```

- `Devices` is the folder where the MPC looks for controller scripts. It only looks on the internal drive,
  which is why the files have to be copied there.
- `just-installed.txt` is deleted automatically after 5 minutes. If you switch the MPC off before that, it stays
  there and the message may come back at the next start. It is harmless, and **Uninstall Fire** removes it too.
- On the card, each launcher writes its result to a text file in its own folder: `install-log.txt` or
  `uninstall-log.txt`.

The launchers write nothing else: no system file, project, sample or setting. They download nothing and do not
restart the MPC.

To check for yourself, open [install.sh](Launchers/Install%20Fire/install.sh) and
[uninstall.sh](Launchers/Uninstall%20Fire/uninstall.sh): every step is explained in plain words.

## Uninstall

1. Open **MENU**, go to the last page and press **Uninstall Fire**.
2. In **MENU > Preferences > Enhancements**, turn off **Unverified Controller Scripts**.

This deletes the files listed above, then the `FTB` and `Devices` folders, but only if they are empty. Your
other scripts are left alone.

## Controls

| Fire | MPC |
|---|---|
| PLAY, STOP, REC | Play, stop (twice: cut all sounds), overdub (adds to the existing notes) |
| SHIFT + PLAY / SHIFT + REC | Play from start / Record (replaces the existing notes) |
| SELECT (press, then turn) | Tempo, pad bank or track. SHIFT: tempo in steps of 0.1 |
| SELECT in the Browser | Turn: scroll through the list. Press: open the folder or load the item |
| 4 knobs | 4 Q-Links. The Fire's screen shows the parameter and its value |
| Grey button under the LEDs | Next knob page: Q-Links 1 to 4, 5 to 8, 9 to 12, 13 to 16. SHIFT: previous page |
| SHIFT + knob | Fine adjust |
| ALT + knob | Two pages further, while held |
| GRID ◀ ▶ | Pad bank |
| BROWSER / PATTERN/SONG | Browser / Song |

| Layout | What the Fire's pads do |
|---|---|
| DRUM | The 4 pad banks side by side, with the active bank in colour |
| STEP | The Step Sequencer on the top row. GRID ◀ ▶ changes bars |
| NOTE | Pad Perform on the 16 pads on the left |
| PERFORM | Clip launcher. Hold a pad on an empty slot to create a clip. SHIFT + pad stops the track, ALT + pad copies the clip, ALT + empty slot pastes it, SHIFT + ALT + pad deletes the clip, SHIFT + ALT + STOP stops all clips, MUTE launches the row and lights up while it plays, PATTERN and GRID scroll |

| SHIFT + | Opens or triggers |
|---|---|
| BROWSER | MPC menu |
| STEP | Grid View |
| NOTE | Timing Correct |
| DRUM | Tap tempo |
| PERFORM | Arrange |
| PATTERN/SONG | Metronome |
| STOP | Count-in |
| GRID ◀ / ▶ | Undo / Redo |

## Change a shortcut with Claude, for free

No coding skills and no subscription needed: see **[CUSTOMIZE.md](CUSTOMIZE.md)**.

## Credits and licence

- [MIT](LICENSE) licence.
- Fire pad and screen format: [akai-fire-handler](https://github.com/jamisonx-dev/akai-fire-handler) (MIT)
  and the "Decoding the Akai Fire" series by [SEGGER](https://blog.segger.com).
- Controller script and launcher documentation: inMusic's
  [MPC SDK](https://github.com/inmusic-software/mpc-sdk).
