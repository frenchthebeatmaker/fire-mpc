# Change a shortcut with Claude, for free

🇬🇧 **English** | 🇫🇷 [Français](CUSTOMIZE.fr.md)

You do this in a normal chat on [claude.ai](https://claude.ai) or in the Claude app. You replace a few lines in
one file, then install again from the SD card.

## 1. Ask for the change

Start a new chat and attach these two files:

- `CLAUDE.md`, the instructions for Claude;
- `Launchers/Install Fire/ftbFire.lua`, the script.

Then copy this message and change the first line. You can write in your own language.

> I want SHIFT + NOTE to open Track Mute instead of Timing Correct.
>
> Follow the instructions in CLAUDE.md. Do not send the whole file back: only give me the exact block to find in
> ftbFire.lua and the block to replace it with. Explain in one sentence what changes.

## 2. Make the change

1. Keep a copy of `ftbFire.lua`, so that you can go back.
2. Open `ftbFire.lua` in a plain text editor: Notepad on Windows, TextEdit on Mac. Not Word.
3. Find the block Claude gave you (Ctrl + F or Cmd + F), replace it and save. The file must still be called
   `ftbFire.lua`, without `.txt` at the end.

## 3. Install again

1. Replace `ftbFire.lua` in `Launchers/Install Fire` on your SD card.
2. On the MPC, press **Install Fire**, then turn **Unverified Controller Scripts** off and on again.

## If it stops working

- Put your copy of `ftbFire.lua` back and install again.
- Or tell Claude what happens, in the same chat.
- To stop everything: press **Uninstall Fire**, then turn off **Unverified Controller Scripts**. Unplugging the
  Fire also stops the script.

Claude can make mistakes. Change **one thing at a time**, and try it before moving on to the next.
