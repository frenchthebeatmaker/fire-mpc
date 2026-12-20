-----------------------------------------------------------------------------------------------
-- ftbFire.lua: use an Akai Fire to control an MPC
--
-- Everything sent to the Fire goes through an allowlist:
--   * LED CCs for the buttons and the 4 knob page LEDs (ledWhitelist), values 0 to 4
--     (and 0x10 to turn the page LEDs off)
--   * SysEx 0x65 (pad colours) and 0x0E (screen image) ONLY (sysexWhitelist)
-- NEVER send SysEx 0x78 or 0x79 (they overwrite the Fire's factory calibration, for good) or
-- 0x72 (DFU mode). sendFireSysex is the ONLY function that sends SysEx.
-- Pad and screen SysEx: akai-fire-handler (jamisonx-dev, MIT), checked on a real Fire
-----------------------------------------------------------------------------------------------

------------------------------------------ CONSTANTS ------------------------------------------

local deviceName = "ftbFire"; -- must be the file name

-- The Fire sends everything on MIDI channel 1, which is 0 in the MPC API
local fireChannel = 0;
local fireOutputPort = 0;      -- the only output port in the .ini

-- Buttons (note on 0x7F when pressed, real note off when released)
local selectPressNote = 25;
local knobPageNote = 26;       -- grey button under the 4 LEDs CHANNEL, MIXER, USER 1, USER 2
local stepNote = 44;
local noteNote = 45;
local drumNote = 46;
local performNote = 47;
local patternSongNote = 50;   -- PATTERN/SONG (SHIFT: METRONOME)
local muteFirstNote = 36;      -- MUTE buttons of rows 1 to 4: notes 36 to 39
local patternUpNote = 31;
local patternDownNote = 32;
local browserNote = 33;
local gridLeftNote = 34;
local gridRightNote = 35;
local shiftNote = 48;
local altNote = 49;
local playNote = 51;
local stopNote = 52;
local recNote = 53;

-- Button ranges taken over by the script, so that they do not play notes on the track
local buttonRanges = { { 25, 26 }, { 31, 53 } };

-- The 4 endless knobs: CC 16 to 19, and a touch note with the same number
local knobFirstCC = 16;
local knobCount = 4;

-- SELECT encoder: CC 118, relative (1 to 63 = +, 65 to 127 = -), one message per click
local selectCC = 118;

-- Tempo: MPC limits, step per click (SHIFT: fine step)
local bpmMin = 20;
local bpmMax = 999;
local bpmStep = 1.0;
local bpmFineStep = 0.1;

-- Grid: 4 rows of 16, note = 54 + 16 * row + column (row 0 at the top)
local padFirstNote = 54;
local padRows = 4;
local padColumns = 16;

-- The Fire's 16 columns show the MPC's 4 pad banks side by side (A, B, C, D)
local bankCount = 4;
local padsPerBank = 16;
local otherBankGrey = 6;           -- banks not on screen: very dim grey (0 to 127)

-- Timer: 100 ms; colours are read on every tick, REC blinks every 3 ticks
local timerIntervalMs = 100;
local blinkTicks = 3;

-- Button LEDs: CC on channel 1, CC number = the button's note number (SEGGER, part 2).
-- Seen on a real Fire: PLAY 1 = green, 4 = yellow; REC 1 = red, 4 = yellow;
-- STOP 1 and 4 = yellow.
local ledOff = 0;
local ledColourDull = 1;       -- green (PLAY) or red (REC), dull
local ledColourBright = 3;     -- green (PLAY) or red (REC), bright
local ledYellow = 4;           -- bright yellow (STOP)

-- The only CCs allowed to the Fire. sendButtonLed refuses anything else.
-- Knob page LEDs: a single CC, 0 to 3 = CHANNEL, MIXER, USER 1, USER 2 (measured on a real
-- Fire; the table on blog.segger.com counts them from 1 to 4, which is one step off).
-- 0x10 = all off, according to that same table.
local knobPageLed = 0x1B;
local knobPageLedOff = 0x10;

local ledWhitelist = {
    [knobPageLed] = true,
    [playNote] = true, [stopNote] = true, [recNote] = true,
    [stepNote] = true, [noteNote] = true, [drumNote] = true, [performNote] = true,
    [muteFirstNote] = true, [muteFirstNote + 1] = true,
    [muteFirstNote + 2] = true, [muteFirstNote + 3] = true,
};
local ledRowPlaying = 2;       -- MUTE buttons: bright green (SEGGER, part 2)
local ledModeOn = 1;           -- LED of the active layout button (STEP, DRUM...)

-- The only SysEx commands allowed to the Fire. sendFireSysex refuses anything else.
local sysexPadColours = 0x65;
local sysexScreenImage = 0x0E;
local sysexWhitelist = { [sysexPadColours] = true, [sysexScreenImage] = true };

-------------------------------------------- STATE --------------------------------------------

local shiftHeld = false;
local altHeld = false;
local knobPage = 0;            -- knob page (0 to 3), set by the grey button
local blinkOn = false;
local tick = 0;
local ledCache = {};           -- last value sent per CC, to avoid flooding the Fire
local padCache = {};           -- last colour sent per Fire pad ("r,g,b")
local lastScreenText = nil;    -- last text shown, to send the image only when needed

-- SELECT encoder modes: press for the next one, turn to change its value (except in the Browser,
-- see isBrowsing)
local encoderModes = { "TEMPO", "BANK", "TRACK" };
local encoderMode = 1;

---------------------------------------- SENDING SYSEX ----------------------------------------

-- The ONLY function that sends SysEx to the Fire. Refuses any command that is not on the
-- allowlist and any byte outside 0 to 127. Format: 47 7F 43, command, length as two 7-bit bytes,
-- data (without F0 and F7, which the API adds).
local function sendFireSysex(command, payload)
    if not sysexWhitelist[command] then
        return false;
    end
    local n = #payload;
    if n == 0 or n > 2000 then
        return false;
    end
    for i = 1, n do
        local b = payload[i];
        if type(b) ~= "number" or b < 0 or b > 127 or b ~= math.floor(b) then
            return false;
        end
    end

    local parts = { string.char(0x47, 0x7F, 0x43, command, (n >> 7) & 0x7F, n & 0x7F) };
    local chunk = 200;
    for i = 1, n, chunk do
        parts[#parts + 1] = string.char(table.unpack(payload, i, math.min(i + chunk - 1, n)));
    end
    ftbFire.midiOut.SendMIDISysex(table.concat(parts), fireOutputPort);
    return true;
end

------------------------------------------- HELPERS -------------------------------------------

-- The API numbers the Q-Links in rows of 4 from the bottom, the MPC XL shows them in columns:
-- index 0 is Q-Link 4, index 1 is Q-Link 8 (measured on the XL).
-- Converts the number on screen (1 to 16) to the API index.
local function qlinkIndexForNumber(number)
    local n = number - 1;
    return (3 - n % 4) * 4 + n // 4;
end

-- Active page: set by the grey button, shifted by 2 while ALT is held (SHIFT: fine adjust)
local function activeKnobPage()
    return (knobPage + (altHeld and 2 or 0)) % 4;
end

-- Number (1 to 16) of the Q-Link controlled by knob k (0 to 3): 4 per page
local function qlinkNumberForKnob(k)
    return activeKnobPage() * 4 + k + 1;
end

local function qlinkIndexForKnob(k)
    return qlinkIndexForNumber(qlinkNumberForKnob(k));
end

local function numQLinks()
    local ok, n = pcall(function() return mpc.controlSurface.qlinks.GetNumQLinks(); end);
    if ok and n then
        return n;
    end
    return 0;
end

local function qlinkProperty(index, name)
    local ok, v = pcall(function() return mpc.controlSurface.qlinks[index][name].value; end);
    if ok and type(v) == "string" then
        -- The screen font is ASCII only
        return (v:gsub("∞", "INF"):gsub("−", "-"):gsub("[\128-\255]+", " "));
    end
    return "";
end

-- The MPC's fine adjust keeps the tempo on whole numbers (Live III). While SHIFT is held, a knob
-- that controls the tempo goes through the script instead, in 0.1 BPM steps (see HandleMIDICC).
local tempoKnobs = {};         -- knobs (0 to 3) handled by the script

local function controlsTempo(index)
    local name = string.lower(qlinkProperty(index, "TargetName"));
    return string.find(name, "tempo", 1, true) ~= nil or string.find(name, "bpm", 1, true) ~= nil;
end

local function releaseTempoKnob(k)
    if tempoKnobs[k] then
        tempoKnobs[k] = nil;
        ftbFire.mappings.script.RemoveCCToScript(fireChannel, knobFirstCC + k);
    end
end

-- Maps (again) the knobs to Q-Links, according to the modifiers being held
local function updateKnobBindings()
    local qlinks = ftbFire.mappings.controlSurface.qlinks;
    local available = numQLinks();

    -- SHIFT held: fine adjust, as for the tempo
    pcall(function() qlinks.SetQLinkFineAdjust(shiftHeld); end);

    for k = 0, knobCount - 1 do
        local cc = knobFirstCC + k;
        qlinks.RemoveInfiniteCCToQLink(fireChannel, cc);
        releaseTempoKnob(k);

        local index = qlinkIndexForKnob(k);
        if shiftHeld and index < available and controlsTempo(index) then
            tempoKnobs[k] = true;
            ftbFire.mappings.script.AddCCToScript(fireChannel, cc);
        elseif index < available then
            qlinks.AddInfiniteCCToQLink(fireChannel, cc, index);
        end
    end
end

local function clearKnobBindings()
    local qlinks = ftbFire.mappings.controlSurface.qlinks;
    pcall(function() qlinks.SetQLinkFineAdjust(false); end);
    for k = 0, knobCount - 1 do
        qlinks.RemoveInfiniteCCToQLink(fireChannel, knobFirstCC + k);
        releaseTempoKnob(k);
    end
end

-- Calls fn for every note taken over by the script: buttons and knob touch notes
local function forEachScriptNote(fn)
    for _, range in ipairs(buttonRanges) do
        for note = range[1], range[2] do
            fn(note);
        end
    end
    for k = 0, knobCount - 1 do
        fn(knobFirstCC + k);
    end
end

-- Signed delta of a knob or of the encoder (7-bit two's complement)
local function decodeRelative(value)
    if value < 64 then
        return value;
    end
    return value - 128;
end

--------------------------------------------- LEDS --------------------------------------------

-- The only function that sends a CC to the Fire: one LED, checked against the allowlist
local function sendButtonLed(cc, value)
    if not ledWhitelist[cc] then
        return;
    end
    local pageOff = cc == knobPageLed and value == knobPageLedOff;
    if type(value) ~= "number" or (not pageOff and (value < 0 or value > 4)) then
        return;
    end
    if ledCache[cc] == value then
        return;
    end
    ledCache[cc] = value;
    ftbFire.midiOut.SendMIDICC(fireChannel, cc, value, fireOutputPort);
end

-- MPC recording state: 0 stopped, 1 armed (blinks), 2 recording (steady)
local function recordingState()
    local r = mpc.sequencer.RecordState.value or 0;
    local o = mpc.sequencer.OverdubState.value or 0;
    return math.max(r, o);
end

local function isRecordArmed()
    return recordingState() == 1;
end

local function refreshLeds()
    local playing = mpc.sequencer.Playing.value;
    local rec = recordingState();

    sendButtonLed(playNote, playing and ledColourBright or ledColourDull);
    sendButtonLed(stopNote, playing and ledOff or ledYellow);

    if rec == 2 then
        sendButtonLed(recNote, ledColourBright);
    elseif rec == 1 then
        sendButtonLed(recNote, blinkOn and ledColourBright or ledOff);
    else
        sendButtonLed(recNote, ledColourDull);
    end
end

local function refreshKnobPageLed()
    sendButtonLed(knobPageLed, activeKnobPage());
end

local function allLedsOff()
    for cc, _ in pairs(ledWhitelist) do
        ledCache[cc] = nil;
        sendButtonLed(cc, cc == knobPageLed and knobPageLedOff or ledOff);
    end
end

--------------------------------------------- PADS --------------------------------------------

-- The Fire's 16 columns show the MPC's 4 banks side by side: columns 1 to 4 = bank A,
-- 5 to 8 = B, 9 to 12 = C, 13 to 16 = D. Each 4 x 4 block is laid out as on the MPC
-- (pad 1 at the bottom left). Virtual pad v: 0 to 63 (bank = v // 16).
local function firePadIndexForVirtualPad(v)
    local bank = v // padsPerBank;
    local p = v % padsPerBank;
    local mpcRow = p // 4;                    -- 0 = bottom row
    local column = bank * 4 + p % 4;
    local fireRow = (padRows - 1) - mpcRow;   -- 0 = top row of the Fire
    return fireRow * padColumns + column;
end

local function currentBank()
    local ok, b = pcall(function() return mpc.controlSurface.pads.CurrentBank.value; end);
    if ok and type(b) == "number" and b >= 0 and b < bankCount then
        return b;
    end
    return 0;
end

local function setCurrentBank(b)
    if b < 0 or b >= bankCount then
        return;
    end
    pcall(function() mpc.controlSurface.pads.CurrentBank.value = b; end);
end

-- ARGB colour (integer) or hex string "#RRGGBB" / "#AARRGGBB" to 8-bit r, g, b
local function parseColour(c)
    if type(c) == "number" then
        return (c >> 16) & 0xFF, (c >> 8) & 0xFF, c & 0xFF;
    end
    if type(c) == "string" then
        local hex = string.match(c, "%x+");
        if hex and #hex >= 6 then
            local v = tonumber(string.sub(hex, -6), 16);
            if v then
                return (v >> 16) & 0xFF, (v >> 8) & 0xFF, v & 0xFF;
            end
        end
    end
    return 0, 0, 0;
end

-- Colour of a virtual pad, in 7 bits for the Fire.
-- The API only gives colours for the 16 pads of the bank on screen: it returns the current
-- lighting, so black for a hidden bank (measured on the XL: CurrentBank 0, pad 1 "#FF0000",
-- pad 17 "#000000"). The other banks are therefore shown in dim grey.
local function virtualPadRGB(v, shownBank)
    if v // padsPerBank ~= shownBank then
        return otherBankGrey, otherBankGrey, otherBankGrey;
    end
    local ok, argb = pcall(function() return mpc.controlSurface.pads[v % padsPerBank].Colour.value; end);
    local r, g, b = parseColour(ok and argb or 0);
    return r >> 1, g >> 1, b >> 1;
end

-- Layouts of the Fire's grid:
--   DRUM: the 4 pad banks side by side (see firePadIndexForVirtualPad)
--   STEP: the top row mirrors the MPC's 16 physical pads. In the MPC's Step Sequencer these are
--         its 16 steps: hitting a Fire pad sets or clears the step (checked on the XL).
--         The other 3 rows are off.
--   NOTE: a 4 x 4 block on the left mirrors the MPC's 16 physical pads, in the same layout.
--         With Pad Perform open on the MPC, the Fire's pads play its notes and chords.
-- STEP and NOTE "mirror" the 16 physical pads; the Fire's other pads are off and captured without
-- doing anything, so that they do not play notes on the track.
local padLayout = "DRUM";

local function isMirrorLayout()
    return padLayout == "STEP" or padLayout == "NOTE";
end

-- Fire pad (index 0 to 63) that stands for physical pad i (0 to 15) in a mirror layout
local function mirrorIndexForPad(i)
    if padLayout == "STEP" then
        return i;                              -- top row, step 1 on the left
    end
    return firePadIndexForVirtualPad(i);       -- left 4 x 4 block (bank A)
end

-- PERFORM: the Fire's grid is a window of 16 columns (tracks) x 4 rows (scenes) onto the Clip
-- Matrix (clipMatrixAperture, one per controller). Clip states, from the official MPK script:
-- < 2 empty, 2 stopped, 3 to 5 playing (3 and 5 in transition), >= 6 recording
-- (6, 8, 9, 11 in transition).
local function aperture()
    return ftbFire.clipMatrixAperture;
end

local function clipRGB(column, row)
    local ok, colour, state = pcall(function()
        local clip = aperture().clipProperties[column][row];
        return clip.Colour.value, clip.State.value;
    end);
    if not ok or type(state) ~= "number" or state < 2 then
        return 0, 0, 0;
    end
    local transitional = state == 3 or state == 5 or state == 6 or state == 8 or state == 9 or state == 11;
    if transitional and (tick // 2) % 2 == 0 then
        return 0, 0, 0;                         -- blinking: launch or stop pending
    end
    if state >= 6 then
        return 127, 0, 0;                       -- recording: red
    end
    local r, g, b = parseColour(colour or 0);
    r, g, b = r >> 1, g >> 1, b >> 1;
    if state == 2 then
        return r // 4, g // 4, b // 4;          -- stopped: clip colour, dull
    end
    return r, g, b;                             -- playing: clip colour, bright
end

-- PERFORM: the MUTE button of a row lights up when all the clips of that row are playing, and
-- blinks while they are waiting to start or stop
local function rowLed(row)
    local found, pending = false, false;
    for column = 0, padColumns - 1 do
        local ok, state = pcall(function()
            return aperture().clipProperties[column][row].State.value;
        end);
        if ok and type(state) == "number" and state >= 2 then
            if state == 2 then
                return ledOff;                  -- a clip of this row is stopped
            end
            found = true;
            pending = pending or state == 3 or state == 5;
        end
    end
    if not found or (pending and (tick // 2) % 2 == 0) then
        return ledOff;
    end
    return ledRowPlaying;
end

local function refreshRowLeds()
    for row = 0, padRows - 1 do
        sendButtonLed(muteFirstNote + row, padLayout == "PERFORM" and rowLed(row) or ledOff);
    end
end

local function setupAperture()
    pcall(function()
        aperture().SetColumns(padColumns);
        aperture().SetRows(padRows);
        aperture().SetFollowsTUI(true);
        aperture().SetLabel("Fire FTB");
    end);
end

-- Colour wanted for each Fire pad (index 0 to 63), according to the layout
local function firePadColours()
    local colours = {};
    for index = 0, padRows * padColumns - 1 do
        colours[index] = { 0, 0, 0 };
    end
    if padLayout == "PERFORM" then
        for row = 0, padRows - 1 do
            for column = 0, padColumns - 1 do
                local r, g, b = clipRGB(column, row);
                colours[row * padColumns + column] = { r, g, b };
            end
        end
    elseif isMirrorLayout() then
        for i = 0, padsPerBank - 1 do
            local ok, argb = pcall(function() return mpc.controlSurface.pads[i].Colour.value; end);
            local r, g, b = parseColour(ok and argb or 0);
            colours[mirrorIndexForPad(i)] = { r >> 1, g >> 1, b >> 1 };
        end
    else
        local shownBank = currentBank();
        for v = 0, bankCount * padsPerBank - 1 do
            local r, g, b = virtualPadRGB(v, shownBank);
            colours[firePadIndexForVirtualPad(v)] = { r, g, b };
        end
    end
    return colours;
end

-- Sends the pads whose colour has changed (all of them if force), in a single SysEx
local function refreshPads(force)
    local colours = firePadColours();
    local payload = {};
    for index = 0, padRows * padColumns - 1 do
        local c = colours[index];
        local key = c[1] .. "," .. c[2] .. "," .. c[3];
        if force or padCache[index] ~= key then
            padCache[index] = key;
            payload[#payload + 1] = index;
            payload[#payload + 1] = c[1];
            payload[#payload + 1] = c[2];
            payload[#payload + 1] = c[3];
        end
    end
    if #payload > 0 then
        sendFireSysex(sysexPadColours, payload);
    end
end

local function allPadsOff()
    local payload = {};
    for index = 0, padRows * padColumns - 1 do
        payload[#payload + 1] = index;
        payload[#payload + 1] = 0;
        payload[#payload + 1] = 0;
        payload[#payload + 1] = 0;
    end
    padCache = {};
    sendFireSysex(sysexPadColours, payload);
end

-- Fire pad mappings for the current layout (add = true to add them, false to remove them)
local function mapPads(add)
    local mappings = ftbFire.mappings;
    if padLayout == "PERFORM" then
        -- All pads go to the script, which launches the clips (HandleMIDINoteOn)
        for index = 0, padRows * padColumns - 1 do
            if add then
                mappings.script.AddNoteToScript(fireChannel, padFirstNote + index);
            else
                mappings.script.RemoveNoteToScript(fireChannel, padFirstNote + index);
            end
        end
    elseif isMirrorLayout() then
        local mirrored = {};
        for i = 0, padsPerBank - 1 do
            local index = mirrorIndexForPad(i);
            mirrored[index] = true;
            if add then
                mappings.pads.AddNoteToMpcPad(fireChannel, padFirstNote + index, i);
            else
                mappings.pads.RemoveNoteToMpcPad(fireChannel, padFirstNote + index);
            end
        end
        for index = 0, padRows * padColumns - 1 do
            if not mirrored[index] then
                if add then
                    mappings.script.AddNoteToScript(fireChannel, padFirstNote + index);
                else
                    mappings.script.RemoveNoteToScript(fireChannel, padFirstNote + index);
                end
            end
        end
    else
        for v = 0, bankCount * padsPerBank - 1 do
            local note = padFirstNote + firePadIndexForVirtualPad(v);
            if add then
                mappings.pads.AddNoteToVirtualPad(fireChannel, note, v);
            else
                mappings.pads.RemoveNoteToVirtualPad(fireChannel, note);
            end
        end
    end
end

local function bindPads()
    mapPads(true);
end

local function unbindPads()
    mapPads(false);
end

-- Layout button LEDs: the active layout's LED is on
local function refreshLayoutLeds()
    sendButtonLed(stepNote, padLayout == "STEP" and ledModeOn or ledOff);
    sendButtonLed(noteNote, padLayout == "NOTE" and ledModeOn or ledOff);
    sendButtonLed(drumNote, padLayout == "DRUM" and ledModeOn or ledOff);
    sendButtonLed(performNote, padLayout == "PERFORM" and ledModeOn or ledOff);
end

-- PERFORM: holding an empty pad creates a clip in its slot. A pad on an empty slot therefore only
-- acts when it is released (short press) or after the delay (long press).
local longPressTicks = 6;          -- 0.6 s
local clipStateEmpty = 1;
local heldEmptyPads = {};          -- pad note -> tick when it was pressed

local function isEmptySlot(column, row)
    local ok, empty = pcall(function()
        local clip = aperture().clipProperties[column][row];
        return clip.State.value == clipStateEmpty and not clip.IsArrangement.value;
    end);
    return ok and empty;
end

-- Creates a clip in an empty slot. CreateClip counts from the start of the whole matrix, not from
-- the Fire's window, hence the conversion. Nothing happens if the slot turns out not to be empty,
-- or in the matrix of the master tracks.
local function createClip(column, row)
    local ok, err = pcall(function()
        if aperture().ActiveMatrix.value == "Master" or not isEmptySlot(column, row) then
            return;
        end
        local globalColumn = aperture().ToGlobalColumn(column);
        local globalRow = aperture().ToGlobalRow(row);
        if not mpc.clipMatrix.HasClip(globalColumn, globalRow) then
            mpc.clipMatrix.CreateClip(globalColumn, globalRow);
            print("[ftbFire] clip created: track " .. globalColumn .. ", row " .. globalRow);
        end
    end);
    if not ok then
        print("[ftbFire] clip not created: " .. tostring(err));
    end
end

-- Deletes the clip in a slot. Does nothing on an empty slot, on the arrangement row or in the
-- matrix of the master tracks.
local function deleteClip(column, row)
    local ok, err = pcall(function()
        local clip = aperture().clipProperties[column][row];
        if aperture().ActiveMatrix.value == "Master" or clip.IsArrangement.value
            or clip.State.value <= clipStateEmpty then
            return;
        end
        local globalColumn = aperture().ToGlobalColumn(column);
        local globalRow = aperture().ToGlobalRow(row);
        if mpc.clipMatrix.HasClip(globalColumn, globalRow) then
            mpc.clipMatrix.DeleteClip(globalColumn, globalRow);
            print("[ftbFire] clip deleted: track " .. globalColumn .. ", row " .. globalRow);
        end
    end);
    if not ok then
        print("[ftbFire] clip not deleted: " .. tostring(err));
    end
end

-- ALT + pad: copies the clip, or pastes it when the slot is empty. Only the position of the copied
-- clip is kept, in the whole matrix: the MPC makes the copy when pasting. A paste never replaces an
-- existing clip.
local copiedClip = nil;            -- { column, row } in the whole matrix, nil: nothing copied

local function copyOrPasteClip(column, row)
    local ok, err = pcall(function()
        local clip = aperture().clipProperties[column][row];
        if aperture().ActiveMatrix.value == "Master" or clip.IsArrangement.value
            or clip.State.value < clipStateEmpty then
            return;
        end
        local globalColumn = aperture().ToGlobalColumn(column);
        local globalRow = aperture().ToGlobalRow(row);
        if mpc.clipMatrix.HasClip(globalColumn, globalRow) then
            copiedClip = { globalColumn, globalRow };
            mpc.ui.ShowTUIFeedback("Clip copied");
        elseif copiedClip == nil or not mpc.clipMatrix.HasClip(copiedClip[1], copiedClip[2]) then
            mpc.ui.ShowTUIFeedback("No clip to paste");
        else
            mpc.clipMatrix.CopyClip(copiedClip[1], copiedClip[2], globalColumn, globalRow);
            mpc.ui.ShowTUIFeedback("Clip pasted");
            print("[ftbFire] clip pasted: track " .. globalColumn .. ", row " .. globalRow);
        end
    end);
    if not ok then
        print("[ftbFire] copy or paste failed: " .. tostring(err));
    end
end

-- Called by the timer: creates the clips of the empty pads held long enough
local function checkLongPresses()
    for note, pressTick in pairs(heldEmptyPads) do
        if padLayout ~= "PERFORM" then
            heldEmptyPads[note] = nil;
        elseif tick - pressTick >= longPressTicks then
            heldEmptyPads[note] = nil;
            local index = note - padFirstNote;
            createClip(index % padColumns, index // padColumns);
        end
    end
end

-- Pad released before the delay: a normal launch
local function releasePerformPad(note)
    if heldEmptyPads[note] == nil then
        return;
    end
    heldEmptyPads[note] = nil;
    if padLayout == "PERFORM" then
        local index = note - padFirstNote;
        pcall(function() aperture().TriggerClip(index % padColumns, index // padColumns); end);
    end
end

-- PERFORM: a pad launches its clip; SHIFT + pad stops the track's clips; ALT + pad copies
-- the clip, or pastes it into an empty slot; SHIFT + ALT + pad deletes the clip
local function handlePerformPad(note)
    local index = note - padFirstNote;
    local row = index // padColumns;
    local column = index % padColumns;
    if shiftHeld and altHeld then
        deleteClip(column, row);
    elseif shiftHeld then
        pcall(function() aperture().StopClipsOnTrack(column); end);
    elseif altHeld then
        copyOrPasteClip(column, row);
    elseif isEmptySlot(column, row) then
        heldEmptyPads[note] = tick;
    else
        pcall(function() aperture().TriggerClip(column, row); end);
    end
end

-- PERFORM: SHIFT + ALT + STOP stops all the clips, of the normal and of the master tracks. The
-- sequencer keeps running.
local function stopAllClips()
    pcall(function() mpc.clipMatrix.StopAllClips(); end);
    pcall(function() mpc.masterClipMatrix.StopAllClips(); end);
end

-- PERFORM: the MUTE buttons of the 4 rows launch the whole row (scene)
local function handlePerformRow(row)
    pcall(function() aperture().TriggerRow(row); end);
end

-- PERFORM: PATTERN up / down scroll the rows (scenes), GRID left / right the columns (tracks).
-- The window then stops following the MPC's screen. MoveToColumn is used by the official MPK
-- script; MoveToRow is assumed to work the same way (not checked).
local apertureRow = 0;
local apertureColumn = 0;

local function moveAperture(rowDelta, columnDelta)
    heldEmptyPads = {};            -- the pads no longer stand for the same slots
    apertureRow = math.max(0, apertureRow + rowDelta);
    apertureColumn = math.max(0, apertureColumn + columnDelta);
    pcall(function() aperture().SetFollowsTUI(false); end);
    pcall(function() aperture().MoveToRow(apertureRow); end);
    pcall(function() aperture().MoveToColumn(apertureColumn); end);
    refreshPads(false);
end

local function setPadLayout(layout)
    if layout == padLayout then
        return;
    end
    unbindPads();
    padLayout = layout;
    bindPads();
    refreshPads(true);
    refreshLayoutLeds();
    -- SHIFT and ALT only send one press and one release: if a release gets lost, the script would
    -- stay stuck. So both are reset whenever the layout changes.
    shiftHeld = false;
    altHeld = false;
    updateKnobBindings();
end

------------------------------------------ MPC MODES ------------------------------------------

-- mpc.engineMode: RequestModeChange(mode) and the name of the current mode. Mode names can differ
-- between versions, so they are matched by keyword.
local function currentMpcMode()
    local ok, v = pcall(function() return mpc.engineMode.CurrentMode.value; end);
    if ok and type(v) == "string" then
        return v;
    end
    ok, v = pcall(function() return mpc.engineMode.GetCurrentMode(); end);
    if ok and type(v) == "string" then
        return v;
    end
    return nil;
end

local function availableMpcModes()
    local ok, modes = pcall(function() return mpc.engineMode.GetAvailableModes(); end);
    local names = {};
    if ok and modes ~= nil then
        pcall(function()
            for _, name in pairs(modes) do
                names[#names + 1] = tostring(name);
            end
        end);
    end
    return names;
end

local function isStepMode(name)
    return name ~= nil and string.find(string.lower(name), "step", 1, true) ~= nil;
end

local function isPadPerformMode(name)
    return name ~= nil and string.find(string.lower(name), "perform", 1, true) ~= nil;
end

local function isClipMatrixMode(name)
    if name == nil then
        return false;
    end
    local lower = string.lower(name);
    return string.find(lower, "matrix", 1, true) ~= nil or string.find(lower, "clip", 1, true) ~= nil;
end

-- The current mode is called "Main Mode" on the main screen (read on the XL);
-- GetAvailableModes() comes back empty. So likely names are tried, and the result is checked.
local stepModeCandidates = {
    "Step Sequencer Mode", "Step Sequencer", "Step Seq Mode", "Step Seq", "StepSequencerMode",
};
local mainModeCandidates = { "Main Mode", "Main" };
local clipMatrixModeCandidates = {
    "Clip Matrix Mode", "Clip Launch Mode", "Matrix Mode", "Clip Matrix", "Clip Launch",
};
local padPerformModeCandidates = {
    "Pad Perform Mode", "Pad Perform", "PadPerform Mode", "Note Mode",
};

-- Popup open on the MPC (Pad Perform is a popup, not a mode: seen on the XL)
local function currentMpcPopup()
    local ok, v = pcall(function() return mpc.engineMode.CurrentPopup.value; end);
    if ok and type(v) == "string" then
        return v;
    end
    ok, v = pcall(function() return mpc.engineMode.GetCurrentPopup(); end);
    if ok and type(v) == "string" then
        return v;
    end
    return "";
end

-- Asks the MPC for the first mode that works among the candidates (and among the available modes
-- that contain the keyword). It worked if the call returns true or if the mode changes.
local function requestMpcMode(candidates, pattern)
    local names = {};
    for _, name in ipairs(availableMpcModes()) do
        if string.find(string.lower(name), pattern, 1, true) then
            names[#names + 1] = name;
        end
    end
    for _, name in ipairs(candidates) do
        names[#names + 1] = name;
    end

    local before = currentMpcMode();
    for _, name in ipairs(names) do
        local ok, result = pcall(function() return mpc.engineMode.RequestModeChange(name); end);
        local now = currentMpcMode();
        if ok and (result == true or (now ~= nil and now ~= before)) then
            return true;
        end
    end
    return false;
end

-- The Fire's layout follows the MPC: Pad Perform popup -> NOTE, Step Sequencer -> STEP, else DRUM
local lastMpcMode = nil;

local function followMpcMode()
    local mode = currentMpcMode();
    if mode == nil then
        return;
    end
    local key = mode .. "|" .. currentMpcPopup();
    if key == lastMpcMode then
        return;
    end
    lastMpcMode = key;
    if isPadPerformMode(currentMpcPopup()) or isPadPerformMode(mode) then
        setPadLayout("NOTE");
    elseif isClipMatrixMode(mode) then
        setPadLayout("PERFORM");
    elseif isStepMode(mode) then
        setPadLayout("STEP");
    else
        setPadLayout("DRUM");
    end
end

-------------------------------------------- TEMPO --------------------------------------------

local function currentBpm()
    local ok, bpm = pcall(function() return mpc.project.BPM.value; end);
    if ok and type(bpm) == "number" then
        return bpm;
    end
    return nil;
end

-- Sets the tempo: the BPM property first, otherwise SetBPM on the current sequence
local function setBpm(bpm)
    bpm = math.max(bpmMin, math.min(bpmMax, bpm));
    bpm = math.floor(bpm * 10 + 0.5) / 10;
    local before = currentBpm();
    pcall(function() mpc.project.BPM.value = bpm; end);
    if currentBpm() ~= before then
        return;
    end
    if not pcall(function() mpc.sequencer.currentSequence.SetBPM(bpm); end) then
        pcall(function() mpc.currentSequence.SetBPM(bpm); end);
    end
end

local function nudgeBpm(steps)
    local bpm = currentBpm();
    if bpm == nil then
        return;
    end
    local step = shiftHeld and bpmFineStep or bpmStep;
    setBpm(bpm + steps * step);
end

-------------------------------------------- TRACKS -------------------------------------------

local function currentTrackIndex()
    local ok, v = pcall(function() return mpc.tracks.currentTrack.Index.value; end);
    if ok and type(v) == "number" then
        return v;
    end
    return nil;
end

local function currentTrackName()
    local ok, v = pcall(function() return mpc.tracks.currentTrack.Name.value; end);
    if ok and type(v) == "string" then
        return v;
    end
    return "";
end

local function stepTrack(direction)
    if direction > 0 then
        pcall(function() mpc.tracks.currentTrack.Next(); end);
    else
        pcall(function() mpc.tracks.currentTrack.Previous(); end);
    end
end

-- In the MPC's Browser and Sounds modes, the SELECT encoder acts as the MPC's own data dial: turn
-- to scroll through the list, press to open or load the highlighted item.
local function isBrowsing()
    local mode = currentMpcMode();
    return mode == "Browser" or mode == "Sounds";
end

-- One encoder click in the current mode (delta: signed number of clicks)
local function handleEncoderTurn(delta)
    if isBrowsing() then
        pcall(function() mpc.controlSurface.dataDial.Twist(delta); end);
        return;
    end
    local mode = encoderModes[encoderMode];
    if mode == "TEMPO" then
        nudgeBpm(delta);
        return;
    end
    local direction = delta > 0 and 1 or -1;
    if mode == "BANK" then
        setCurrentBank(currentBank() + direction);
        refreshPads(false);
    elseif mode == "TRACK" then
        stepTrack(direction);
    end
end

-------------------------------------------- SCREEN -------------------------------------------

-- 128 x 64 monochrome OLED screen. Pixel mapping: SEGGER's table
-- ("Decoding the Akai Fire", part 3), also used by akai-fire-handler.
local screenWidth = 128;
local screenHeight = 64;
local screenPayloadLength = 1175;     -- 4 header bytes + pixels

local bitMutate = {
    { 13, 19, 25, 31, 37, 43, 49 },
    { 0, 20, 26, 32, 38, 44, 50 },
    { 1, 7, 27, 33, 39, 45, 51 },
    { 2, 8, 14, 34, 40, 46, 52 },
    { 3, 9, 15, 21, 41, 47, 53 },
    { 4, 10, 16, 22, 28, 48, 54 },
    { 5, 11, 17, 23, 29, 35, 55 },
    { 6, 12, 18, 24, 30, 36, 42 },
};

-- 5 x 7 font, one column per byte, bit 0 at the top
local font = {
    [" "] = { 0x00, 0x00, 0x00, 0x00, 0x00 },
    ["."] = { 0x00, 0x60, 0x60, 0x00, 0x00 },
    [":"] = { 0x00, 0x36, 0x36, 0x00, 0x00 },
    ["-"] = { 0x08, 0x08, 0x08, 0x08, 0x08 },
    ["/"] = { 0x20, 0x10, 0x08, 0x04, 0x02 },
    ["?"] = { 0x02, 0x01, 0x51, 0x09, 0x06 },
    ["%"] = { 0x23, 0x13, 0x08, 0x64, 0x62 },
    ["+"] = { 0x08, 0x08, 0x3E, 0x08, 0x08 },
    ["#"] = { 0x14, 0x7F, 0x14, 0x7F, 0x14 },
    ["("] = { 0x00, 0x1C, 0x22, 0x41, 0x00 },
    [")"] = { 0x00, 0x41, 0x22, 0x1C, 0x00 },
    ["&"] = { 0x36, 0x49, 0x55, 0x22, 0x50 },
    ["_"] = { 0x40, 0x40, 0x40, 0x40, 0x40 },
    [","] = { 0x00, 0x50, 0x30, 0x00, 0x00 },
    ["'"] = { 0x00, 0x05, 0x03, 0x00, 0x00 },
    ["0"] = { 0x3E, 0x51, 0x49, 0x45, 0x3E },
    ["1"] = { 0x00, 0x42, 0x7F, 0x40, 0x00 },
    ["2"] = { 0x42, 0x61, 0x51, 0x49, 0x46 },
    ["3"] = { 0x21, 0x41, 0x45, 0x4B, 0x31 },
    ["4"] = { 0x18, 0x14, 0x12, 0x7F, 0x10 },
    ["5"] = { 0x27, 0x45, 0x45, 0x45, 0x39 },
    ["6"] = { 0x3C, 0x4A, 0x49, 0x49, 0x30 },
    ["7"] = { 0x01, 0x71, 0x09, 0x05, 0x03 },
    ["8"] = { 0x36, 0x49, 0x49, 0x49, 0x36 },
    ["9"] = { 0x06, 0x49, 0x49, 0x29, 0x1E },
    ["A"] = { 0x7E, 0x11, 0x11, 0x11, 0x7E },
    ["B"] = { 0x7F, 0x49, 0x49, 0x49, 0x36 },
    ["C"] = { 0x3E, 0x41, 0x41, 0x41, 0x22 },
    ["D"] = { 0x7F, 0x41, 0x41, 0x22, 0x1C },
    ["E"] = { 0x7F, 0x49, 0x49, 0x49, 0x41 },
    ["F"] = { 0x7F, 0x09, 0x09, 0x09, 0x01 },
    ["G"] = { 0x3E, 0x41, 0x49, 0x49, 0x7A },
    ["H"] = { 0x7F, 0x08, 0x08, 0x08, 0x7F },
    ["I"] = { 0x00, 0x41, 0x7F, 0x41, 0x00 },
    ["J"] = { 0x20, 0x40, 0x41, 0x3F, 0x01 },
    ["K"] = { 0x7F, 0x08, 0x14, 0x22, 0x41 },
    ["L"] = { 0x7F, 0x40, 0x40, 0x40, 0x40 },
    ["M"] = { 0x7F, 0x02, 0x0C, 0x02, 0x7F },
    ["N"] = { 0x7F, 0x04, 0x08, 0x10, 0x7F },
    ["O"] = { 0x3E, 0x41, 0x41, 0x41, 0x3E },
    ["P"] = { 0x7F, 0x09, 0x09, 0x09, 0x06 },
    ["Q"] = { 0x3E, 0x41, 0x51, 0x21, 0x5E },
    ["R"] = { 0x7F, 0x09, 0x19, 0x29, 0x46 },
    ["S"] = { 0x46, 0x49, 0x49, 0x49, 0x31 },
    ["T"] = { 0x01, 0x01, 0x7F, 0x01, 0x01 },
    ["U"] = { 0x3F, 0x40, 0x40, 0x40, 0x3F },
    ["V"] = { 0x1F, 0x20, 0x40, 0x20, 0x1F },
    ["W"] = { 0x3F, 0x40, 0x38, 0x40, 0x3F },
    ["X"] = { 0x63, 0x14, 0x08, 0x14, 0x63 },
    ["Y"] = { 0x07, 0x08, 0x70, 0x08, 0x07 },
    ["Z"] = { 0x61, 0x51, 0x49, 0x45, 0x43 },
};

local function newScreenBuffer()
    local buf = {};
    for i = 1, screenPayloadLength do
        buf[i] = 0;
    end
    buf[1] = 0x00;   -- first band
    buf[2] = 0x07;   -- last band (8 bands of 8 pixels)
    buf[3] = 0x00;   -- first column
    buf[4] = 0x7F;   -- last column
    return buf;
end

local function plot(buf, x, y)
    if x < 0 or x >= screenWidth or y < 0 or y >= screenHeight then
        return;
    end
    local bigX = x + screenWidth * (y // 8);
    local rb = bitMutate[(y % 8) + 1][(bigX % 7) + 1];
    local index = 4 + (bigX // 7) * 8 + rb // 7;  -- zero-based index
    buf[index + 1] = buf[index + 1] | (1 << (rb % 7));
end

-- Draws text in capitals, enlarged by scale
local function drawText(buf, text, x, y, scale)
    local cursor = x;
    for c in string.upper(text):gmatch(".") do
        local glyph = font[c] or font[" "];
        for col = 1, 5 do
            local bits = glyph[col];
            for row = 0, 6 do
                if (bits >> row) & 1 == 1 then
                    for dx = 0, scale - 1 do
                        for dy = 0, scale - 1 do
                            plot(buf, cursor + (col - 1) * scale + dx, y + row * scale + dy);
                        end
                    end
                end
            end
        end
        cursor = cursor + 6 * scale;
    end
end

local function transportText()
    local rec = recordingState();
    if rec == 2 then
        return "REC";
    elseif rec == 1 then
        return "REC ARM";
    elseif mpc.sequencer.Playing.value then
        return "PLAY";
    end
    return "STOP";
end

local function bpmText()
    local ok, bpm = pcall(function() return mpc.project.BPM.value; end);
    if not ok or type(bpm) ~= "number" then
        return "BPM -";
    end
    return string.format("%.1f BPM", bpm);
end

-- Screen text for the encoder mode: large line (value) and small line (detail)
local function modeTexts()
    if isBrowsing() then
        return "BROWSE", "PRESS: OPEN OR LOAD";
    end
    local mode = encoderModes[encoderMode];
    if mode == "TEMPO" then
        return bpmText(), shiftHeld and "SHIFT: 0.1 STEPS" or "";
    elseif mode == "BANK" then
        return "BANK " .. string.sub("ABCD", currentBank() + 1, currentBank() + 1), "";
    elseif mode == "TRACK" then
        local index = currentTrackIndex();
        return "TRACK " .. (index and tostring(index + 1) or "?"), currentTrackName();
    end
    return "", "";
end

-- Touching a knob shows its Q-Link's parameter and value on the screen, which goes back to the
-- encoder mode shortly after the knob is released.
local knobLingerTicks = 15;    -- 1.5 s
local shownKnob = nil;         -- knob on screen (0 to 3), nil: none
local knobHeld = false;
local knobReleaseTick = 0;
local knobPageNames = { "CHANNEL", "MIXER", "USER 1", "USER 2" };
local pageViewTicks = 25;      -- 2.5 s: the page's parameters, after the grey button is pressed
local pageViewUntil = 0;

local function touchKnob(k)
    shownKnob = k;
    knobHeld = true;
    pageViewUntil = 0;         -- a touched knob takes over from the page view
end

local function releaseKnob(k)
    if k == shownKnob then
        knobHeld = false;
        knobReleaseTick = tick;
    end
end

local function forgetKnob()
    shownKnob = nil;
    knobHeld = false;
    pageViewUntil = 0;
end

-- Title, value and parameter name for the touched knob, or nil if there is nothing to show
local function knobTexts()
    if shownKnob ~= nil and not knobHeld and tick - knobReleaseTick >= knobLingerTicks then
        shownKnob = nil;
    end
    if shownKnob == nil then
        return nil;
    end
    local number = qlinkNumberForKnob(shownKnob);
    local index = qlinkIndexForNumber(number);
    local target = qlinkProperty(index, "TargetName");
    local value = qlinkProperty(index, "ValueString");
    if tempoKnobs[shownKnob] then
        value = bpmText();
    end
    if target == "" and value == "" then
        target = "NO ASSIGNMENT";
    end
    return "Q-LINK " .. number .. (shiftHeld and "  FINE" or ""), value, target;
end

-- Page view: the names of the 4 parameters, one per line, or nil when not in this view
local function pageLines()
    if tick >= pageViewUntil then
        return nil;
    end
    local lines = {};
    for k = 0, knobCount - 1 do
        local number = qlinkNumberForKnob(k);
        local target = qlinkProperty(qlinkIndexForNumber(number), "TargetName");
        lines[#lines + 1] = string.sub(number .. " " .. (target ~= "" and target or "-"), 1, 21);
    end
    return lines;
end

-- Screen: mode at the top, large value, detail, transport state at the bottom.
-- Only redrawn when the text has changed (also called by the timer).
local function refreshScreen()
    local lines = pageLines();
    if lines ~= nil then
        local key = "PAGE|" .. table.concat(lines, "|");
        if key ~= lastScreenText then
            lastScreenText = key;
            local buf = newScreenBuffer();
            drawText(buf, "Q-LINKS  " .. knobPageNames[activeKnobPage() + 1], 0, 0, 1);
            for i, line in ipairs(lines) do
                drawText(buf, line, 0, 4 + i * 12, 1);
            end
            sendFireSysex(sysexScreenImage, buf);
        end
        return;
    end

    local header, value, detail = knobTexts();
    if header == nil then
        value, detail = modeTexts();
        header = isBrowsing() and "SELECT"
            or encoderModes[encoderMode] .. "  " .. encoderMode .. "/" .. #encoderModes;
    end
    local transport = transportText();
    local key = header .. "|" .. value .. "|" .. detail .. "|" .. transport;
    if key == lastScreenText then
        return;
    end
    lastScreenText = key;

    local buf = newScreenBuffer();
    drawText(buf, header, 0, 0, 1);
    -- 10 large characters; a longer value is drawn small rather than cut off
    if #value <= 10 then
        drawText(buf, value, 0, 12, 2);
    else
        drawText(buf, string.sub(value, 1, 21), 0, 16, 1);
    end
    drawText(buf, string.sub(detail, 1, 21), 0, 32, 1);
    drawText(buf, transport, 0, 46, 2);
    sendFireSysex(sysexScreenImage, buf);
end

local function clearScreen()
    lastScreenText = nil;
    sendFireSysex(sysexScreenImage, newScreenBuffer());
end

-- Everything that depends on the transport: LEDs and screen
local function refreshTransportDisplay()
    refreshLeds();
    refreshScreen();
end

-- REC armed: the timer makes it blink (see HandleTimer)
local function updateBlinkTimer()
    if not isRecordArmed() then
        blinkOn = false;
    end
    refreshTransportDisplay();
end

------------------------------------------ TRANSPORT ------------------------------------------

local function handlePlay()
    if shiftHeld then
        mpc.sequencer.TogglePlayStart(); -- SHIFT + PLAY: from the start
    else
        mpc.sequencer.TogglePlay();      -- PLAY: from the current position
    end
end

-- The Fire's STOP = the MPC's STOP: mpc.sequencer.Stop() on every press, for the native behaviour
-- (a second press cuts all sounds). Fallback: toggle playback.
local function handleStop()
    if not pcall(function() mpc.sequencer.Stop(); end) and mpc.sequencer.Playing.value then
        mpc.sequencer.TogglePlay();
    end
end

-- Virtual press of an MPC button (controlSurface.<name>.Press then Release, documented by Akai):
-- the Fire triggers exactly what the button on the machine does
local function pressMpcButton(name)
    pcall(function()
        local button = mpc.controlSurface[name];
        button.Press();
        button.Release();
    end);
end

-- Opens an MPC mode or popup by name ("Modes" and "Popups" lists in the official documentation)
local function openMpcWindow(name)
    pcall(function() mpc.engineMode.RequestModeChange(name); end);
end

-- Toggles an on/off sequencer option, with a message on the MPC's screen
local function toggleSequencerOption(getter, setter, label)
    pcall(function()
        local enabled = not mpc.sequencer[getter]();
        mpc.sequencer[setter](enabled);
        mpc.ui.ShowTUIFeedback(label .. (enabled and " ON" or " OFF"));
    end);
end

local function handleRec()
    if shiftHeld then
        mpc.sequencer.Record();          -- SHIFT + REC (LOOP REC): record, replaces the notes
    else
        mpc.sequencer.Overdub();         -- REC: overdub, adds to the existing notes
    end
end

------------------------------------------ CALLBACKS ------------------------------------------
-------------------------------- called by the MPC application --------------------------------

function ftbFire.HandleMIDINoteOn(channel, note, velocity)
    if channel ~= fireChannel or velocity == 0 then
        return;
    end

    if note >= knobFirstCC and note < knobFirstCC + knobCount then
        touchKnob(note - knobFirstCC);
        refreshScreen();
        return;
    end

    -- SHIFT + GRID left / right: Undo / Redo, in every layout (as on the MPC Sample). The others
    -- follow the labels printed on the Fire where they fit: SNAP, TAP, OVERVIEW, METRONOME,
    -- COUNTDOWN
    if shiftHeld and note == gridLeftNote then
        pcall(function() mpc.commandManager.Undo(); end);
        return;
    elseif shiftHeld and note == gridRightNote then
        pcall(function() mpc.commandManager.Redo(); end);
        return;
    elseif shiftHeld and note == browserNote then
        pressMpcButton("menu");                 -- SHIFT + BROWSER: MPC menu
        return;
    elseif shiftHeld and note == stepNote then
        openMpcWindow("Grid View");             -- SHIFT + STEP: note editor
        return;
    elseif shiftHeld and note == performNote then
        openMpcWindow("Arrange");               -- SHIFT + PERFORM (OVERVIEW): arrangement
        return;
    elseif shiftHeld and note == patternSongNote then
        toggleSequencerOption("GetMetronomeEnabled", "SetMetronomeEnabled", "Metronome");
        return;
    elseif shiftHeld and note == drumNote then
        pressMpcButton("tapTempo");             -- SHIFT + DRUM (TAP): tap tempo
        return;
    elseif shiftHeld and note == noteNote then
        openMpcWindow("TC");                    -- SHIFT + NOTE (SNAP): Timing Correct
        return;
    elseif shiftHeld and altHeld and note == stopNote and padLayout == "PERFORM" then
        stopAllClips();                         -- SHIFT + ALT + STOP: stop all clips
        return;
    elseif shiftHeld and note == stopNote then
        toggleSequencerOption("GetCountInEnable", "SetCountInEnable", "Count-in");
        return;
    end

    -- Fire buttons that press an MPC button directly
    if note == browserNote then
        pressMpcButton("browser");
        return;
    elseif note == patternSongNote then
        pressMpcButton("song");
        return;
    end

    -- STEP: GRID left / right change bars in the MPC's Step Sequencer
    if padLayout == "STEP" and note == gridLeftNote then
        pressMpcButton("stepSeqPrev");
        return;
    elseif padLayout == "STEP" and note == gridRightNote then
        pressMpcButton("stepSeqNext");
        return;
    end

    -- PERFORM: pads and MUTE buttons launch clips and scenes
    if padLayout == "PERFORM" then
        if note >= padFirstNote and note < padFirstNote + padRows * padColumns then
            handlePerformPad(note);
            return;
        end
        if note >= muteFirstNote and note < muteFirstNote + padRows then
            handlePerformRow(note - muteFirstNote);
            return;
        end
        if note == patternUpNote then
            moveAperture(-1, 0);
            return;
        elseif note == patternDownNote then
            moveAperture(1, 0);
            return;
        elseif note == gridLeftNote then
            moveAperture(0, -1);
            return;
        elseif note == gridRightNote then
            moveAperture(0, 1);
            return;
        end
    end

    if note == shiftNote then
        shiftHeld = true;
        updateKnobBindings();
    elseif note == altNote then
        altHeld = true;
        updateKnobBindings();
    elseif note == playNote then
        handlePlay();
    elseif note == stopNote then
        handleStop();
    elseif note == recNote then
        handleRec();
    elseif note == stepNote then
        setPadLayout("STEP");
        requestMpcMode(stepModeCandidates, "step");
    elseif note == noteNote then
        setPadLayout("NOTE");
        -- Pad Perform is a popup: it opens after a short delay and the mode stays "Main Mode"
        -- (checked on the XL)
        requestMpcMode(padPerformModeCandidates, "perform");
    elseif note == drumNote then
        setPadLayout("DRUM");
        requestMpcMode(mainModeCandidates, "main");
    elseif note == performNote then
        setPadLayout("PERFORM");
        requestMpcMode(clipMatrixModeCandidates, "matrix");
    elseif note == knobPageNote then
        knobPage = (knobPage + (shiftHeld and 3 or 1)) % 4;   -- SHIFT: previous page
        updateKnobBindings();
        refreshKnobPageLed();
        forgetKnob();
        pageViewUntil = tick + pageViewTicks;
        refreshScreen();
    elseif note == selectPressNote and isBrowsing() then
        pcall(function() mpc.controlSurface.dataDial.Press(); end);
    elseif note == selectPressNote then
        encoderMode = encoderMode % #encoderModes + 1;
        refreshScreen();
    elseif note == gridLeftNote then
        setCurrentBank(currentBank() - 1);
        refreshPads(false);
    elseif note == gridRightNote then
        setCurrentBank(currentBank() + 1);
        refreshPads(false);
    end
    -- The other buttons are captured and do nothing for now
end

function ftbFire.HandleMIDINoteOff(channel, note, velocity)
    if channel ~= fireChannel then
        return;
    end

    if note >= knobFirstCC and note < knobFirstCC + knobCount then
        releaseKnob(note - knobFirstCC);
        return;
    end

    releasePerformPad(note);

    if note == shiftNote then
        shiftHeld = false;
        updateKnobBindings();
    elseif note == altNote then
        altHeld = false;
        updateKnobBindings();
    end
end

function ftbFire.HandleMIDICC(channel, cc, value)
    -- Knobs go straight through AddInfiniteCCToQLink; the SELECT encoder is handled here
    if channel == fireChannel and cc == selectCC then
        handleEncoderTurn(decodeRelative(value));
        refreshScreen();
    elseif channel == fireChannel and tempoKnobs[cc - knobFirstCC] then
        nudgeBpm(decodeRelative(value));
        refreshScreen();
    end
end

function ftbFire.HandleMIDISysex(sysexChars)
end

------------------------------------ INSTALLATION MESSAGES ------------------------------------
-- A launcher cannot show anything, so the script reports what "Install Fire" and
-- "Uninstall Fire" have done.
--   * installed:   install.sh leaves a marker, read on load, and deletes it 5 minutes later
--   * updated:     the marker changes while the old script is still running
--   * uninstalled: the script's .ini is gone from the drive while it is still running in memory

-- Known internal drives, in the same order as in install.sh
local installFolders = {
    "/nvme/MPC Documents/Devices/FTB/",
    "/media/nvme/MPC Documents/Devices/FTB/",
    "/media/acvs-content/MPC Documents/Devices/FTB/"
};
local installMarker = "just-installed.txt";
local installCheckTicks = 10;      -- one check per second
local installedFolder = nil;       -- nil: unknown location, nothing is watched
local uninstallShown = false;
local installShown = false;        -- one message each time the file is loaded

local lastMarker = nil;            -- contents of the last marker seen (installation time)
local pendingTitle = "";
local pendingMessage = nil;        -- message to show once Preferences is open
local pendingTicks = 0;

-- Writes to the MPC's system log (journalctl)
local function trace(text)
    pcall(function() print("[ftbFire] " .. text); end);
end

-- Files are read with loadfile (standard Lua): neither mpc.filesystem nor io exists for controller
-- scripts. loadfile tells a missing file ("cannot open") from a file that is not Lua (syntax
-- error); it does not run anything.
local function fileExists(path)
    local ok, chunk, err = pcall(loadfile, path);
    if not ok then
        return false;
    end
    return chunk ~= nil or not string.find(tostring(err), "cannot open", 1, true);
end

-- Popup with an OK button, so that there is time to read it. The MPC sets the "?" icon:
-- ShowInfoPopup is the only popup available to scripts, and only takes a title, a text and a link.
local function showInstallMessage(title, text)
    local ok, err = pcall(function() mpc.ui.popups.ShowInfoPopup(title, text, ""); end);
    trace("message: " .. title .. (ok and "" or " FAILED " .. tostring(err)));
end

local function readMarker()
    -- The marker is one line of Lua, written by install.sh: return "time"
    local ok, chunk = pcall(loadfile, installedFolder .. installMarker);
    if not ok or chunk == nil then
        return nil;
    end
    local read, v = pcall(chunk);
    return read and tostring(v) or nil;
end

-- Opens Preferences, where the option is, then shows the instructions on top of it.
-- The API cannot select the Enhancements tab or reload the scripts.
local function askForReload(title, text)
    local ok, err = pcall(function() mpc.engineMode.RequestModeChange("Preferences"); end);
    trace("opening Preferences: " .. (ok and "requested" or "FAILED " .. tostring(err)));
    pendingTitle = title;
    pendingMessage = text;
    pendingTicks = 5;              -- 0.5 s, to let the window open
end

local function showPendingMessage()
    if pendingMessage == nil then
        return;
    end
    pendingTicks = pendingTicks - 1;
    if pendingTicks <= 0 then
        showInstallMessage(pendingTitle, pendingMessage);
        pendingMessage = nil;
    end
end

local function announceInstall()
    pendingMessage = nil;
    installedFolder = nil;
    uninstallShown = false;
    for _, folder in ipairs(installFolders) do
        if fileExists(folder .. "ftbFire.ini") then
            installedFolder = folder;
            break;
        end
    end
    if installedFolder ~= nil then
        lastMarker = readMarker() or lastMarker;
    end
    trace("loaded; folder " .. tostring(installedFolder) .. "; marker " .. tostring(lastMarker)
        .. "; loadfile " .. type(loadfile));
    if installedFolder ~= nil and not installShown and fileExists(installedFolder .. installMarker) then
        installShown = true;
        showInstallMessage("Fire script installed", "Your Fire is ready to use.");
    else
        pcall(function() mpc.ui.ShowTUIFeedback("Fire script ready"); end);
    end
end

local function watchUninstall()
    if installedFolder == nil then
        return;
    end
    if fileExists(installedFolder .. "ftbFire.ini") then
        uninstallShown = false;
        local marker = readMarker();
        if marker ~= nil and marker ~= lastMarker then
            lastMarker = marker;
            installShown = false;
            askForReload("Fire script updated", "To load the new version:\n\n"
                .. "1. Go to MENU > Preferences > Enhancements\n"
                .. "2. Turn Unverified Controller Scripts off\n"
                .. "3. Turn it on again");
        end
    elseif not uninstallShown then
        uninstallShown = true;
        askForReload("Fire script uninstalled", "To stop it now:\n\n"
            .. "1. Go to MENU > Preferences > Enhancements\n"
            .. "2. Turn Unverified Controller Scripts off");
    end
end

-- Every 100 ms: pad colours (only the changes are sent), REC blinking
function ftbFire.HandleTimer()
    tick = tick + 1;
    followMpcMode();   -- the Fire's layout follows the MPC's mode
    checkLongPresses();
    refreshPads(false);
    refreshRowLeds();
    refreshKnobPageLed();
    refreshScreen();   -- also follows changes made on the MPC (track, sequence, bank)
    showPendingMessage();
    if tick % installCheckTicks == 0 then
        watchUninstall();
    end
    if tick % blinkTicks == 0 then
        blinkOn = isRecordArmed() and not blinkOn;
        refreshLeds();
    end
end

function ftbFire.OnLoad()
    shiftHeld = false;
    altHeld = false;
    blinkOn = false;
    tick = 0;
    encoderMode = 1;
    knobPage = 0;
    forgetKnob();
    ledCache = {};
    padCache = {};
    lastScreenText = nil;

    forEachScriptNote(function(note)
        ftbFire.mappings.script.AddNoteToScript(fireChannel, note);
    end);
    ftbFire.mappings.script.AddCCToScript(fireChannel, selectCC);

    updateKnobBindings();

    -- Pads: DRUM layout on load (the 4 banks side by side)
    padLayout = "DRUM";
    lastMpcMode = nil;
    apertureRow = 0;
    apertureColumn = 0;
    heldEmptyPads = {};
    copiedClip = nil;
    setupAperture();         -- 16 x 4 window onto the Clip Matrix, for the PERFORM layout
    bindPads();
    refreshPads(true);
    refreshLayoutLeds();
    ftbFire.timer.Start(timerIntervalMs);

    -- LEDs and screen follow the transport and the tempo
    mpc.sequencer.Playing:listen(function() refreshTransportDisplay(); end, deviceName);
    mpc.sequencer.RecordState:listen(function() updateBlinkTimer(); end, deviceName);
    mpc.sequencer.OverdubState:listen(function() updateBlinkTimer(); end, deviceName);
    mpc.project.BPM:listen(function() refreshScreen(); end, deviceName);
    updateBlinkTimer();

    announceInstall();
end

function ftbFire.OnUnload()
    mpc.sequencer.Playing:stopListening(deviceName);
    mpc.sequencer.RecordState:stopListening(deviceName);
    mpc.sequencer.OverdubState:stopListening(deviceName);
    mpc.project.BPM:stopListening(deviceName);
    ftbFire.timer.Stop();

    unbindPads();
    allPadsOff();
    clearScreen();
    allLedsOff();

    forEachScriptNote(function(note)
        ftbFire.mappings.script.RemoveNoteToScript(fireChannel, note);
    end);
    ftbFire.mappings.script.RemoveCCToScript(fireChannel, selectCC);

    clearKnobBindings();
end
