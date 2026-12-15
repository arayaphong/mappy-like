-- Frame trace from the MAME master. Run from cold boot with
-- -autoboot_script tools/mame/trace.lua and these environment variables:
--   MAPPY_FRAMES  number of frames to write (positive)
--   MAPPY_TRACE   path to write to, normally a FIFO the reader created
--
-- Each frame is one MPNF version 2 record, little-endian:
--   40-byte header: magic "MPNF", u32 version 2, u64 frame, u64 raster tick,
--                   u64 audio tick, u32 sample rate, u32 samples in the frame
--   raster: 288 x 224 pixels, 0xAARRGGBB, unrotated, row-major, top to bottom
--   PCM:    3,168 signed 16-bit samples of the 15XX stream at 192,000 Hz
-- Ticks count a 1,536,000 Hz clock from MAME's time zero, which MAME places at
-- the start of VBlank, so VBlank n (counted from zero) is at tick 25,344 (n + 1).
--
-- Video: the machine frame callback runs at the start of each VBlank, after
-- MAME has drawn the frame and swapped its two screen bitmaps, so
-- screen:pixels() then returns the frame drawn at the previous VBlank. The
-- raster of VBlank n is therefore read in the callback of VBlank n + 1. The
-- screen stays live under -video none, and with frameskip 0 the swap happens
-- every frame; docs/master.md records the check against
-- snapshots of the frame just drawn.
--
-- Audio: with sound.hook set, MAME hands the 15XX output stream to
-- register_sound_update before any mixing or resampling, 50 times a second
-- of emulated time, as floats. Sample i is at time i / 192,000 s, so the
-- samples of frame n are 3,168 n to 3,168 n + 3,167: from VBlank n - 1 (tick
-- 25,344 n) up to VBlank n. The 15XX adds waveform (-8..7) x volume (0..15) /
-- 1,024 for each voice, so sample x 1,024 is an exact integer; the script
-- fails if one is not.
--
-- A record is written once its raster and all its samples have arrived, so
-- the script runs past the last VBlank until the sound update that completes
-- the last frame. On any error the script prints a message and exits with
-- status 3, so a failed or short trace is never mistaken for a normal run.
--
-- Optional, for recording scenarios (tools/lib/play.py writes these files):
--   MAPPY_FROM        first frame to write; earlier frames run but are not written
--   MAPPY_INPUT       fixed button events, one per line: FRAME BUTTON press|release
--   MAPPY_SITUATIONS  screen detectors, one per line: NAME X Y W H FNV1A64-HEX
--   MAPPY_PLAN        scripted-play instructions, one per line:
--                       until [!]NAME LIMIT | down BUTTON | up BUTTON | wait N
--                     (until !NAME waits until the situation is no longer seen)
--   MAPPY_STOP        NAME COUNT: end the trace just before the COUNT-th time
--                     situation NAME starts (MAPPY_FRAMES is then a ceiling)
--   MAPPY_EVENTS_OUT  file that receives the button events that were applied
--   MAPPY_SOUND_TRIGGER FRAME:ADDR_HEX:VAL_HEX write byte to :maincpu memory at frame
--   MAPPY_POKE        "FRAME:ADDR=VAL[,ADDR=VAL...][;FRAME:...]" (hex ADDR and VAL): bytes
--                     written into :maincpu memory just before frame FRAME runs (callback
--                     FRAME - 1), as PROBE_POKE in tools/mame/probe.lua
--   MAPPY_AUDIO=0     record no sound: the header gives 0 Hz and 0 samples and
--                     no PCM follows. In mame0289 every sound update handed to
--                     Lua leaks its tables (about 100 KB of Lua memory per
--                     frame, even when the callback ignores them), so long
--                     recordings that need only pictures leave the hook off.
--
-- Buttons: an event for frame F means the game's input read in frame F (the
-- I/O chip reads 50 us after VBlank F - 1) sees it. MAME copies a field's
-- value into its port in the frame notifier that runs before this script's,
-- so a value set in the callback of VBlank c reaches the port at VBlank c + 1:
-- events for frame F are set in callback F - 2 (at start-up for F <= 1). The
-- fields are set with field:set_value, as a player pressing the button.
--
-- Situations: a detector hashes a region of the raster (unrotated
-- coordinates) with 64-bit FNV-1a. The raster read in callback c is the frame
-- of VBlank c - 1, so a scripted-play step that waits for a situation acts in
-- callback c and its events take effect from frame c + 2.

local MAGIC, VERSION = "MPNF", 2
local WIDTH, HEIGHT = 288, 224
local CLOCKS_PER_FRAME = 25344
local SAMPLE_RATE, SAMPLES = 192000, 3168
local SCALE = 1024  -- namco.h MIX_RES for 8 voices
local GIGA, ATTO = 1000000000, 1000000000000000000
local PCM_FORMAT = "<" .. string.rep("i2", SAMPLES)

local function fail(message)
    io.stderr:write("trace.lua: " .. message .. "\n")
    io.stderr:flush()
    os.exit(3)
end

local frames = math.tointeger(tonumber(os.getenv("MAPPY_FRAMES") or ""))
if not frames or frames < 1 then fail("MAPPY_FRAMES must be a positive integer") end
local path = os.getenv("MAPPY_TRACE")
if not path or path == "" then fail("MAPPY_TRACE is not set") end

local machine = manager.machine
local screen = machine.screens[":screen"]
if not screen then fail("no :screen device") end
local sound = machine.sounds[":namco"]
if not sound or sound.outputs ~= 1 then fail("no mono :namco sound device") end
if string.pack("=I4", 1) ~= string.pack("<I4", 1) then
    fail("big-endian hosts are not supported")  -- pixels() is in host byte order
end
local period = screen.refresh_attoseconds  -- 16,499,999,999,932,416 in mame0289
local audio = os.getenv("MAPPY_AUDIO") ~= "0"
local first = math.tointeger(tonumber(os.getenv("MAPPY_FROM") or "0"))
if not first or first < 0 or first >= frames then fail("MAPPY_FROM must be in 0..MAPPY_FRAMES-1") end

local BUTTONS = {
    coin1 = {":COINS", "Coin 1"}, coin2 = {":COINS", "Coin 2"}, service1 = {":COINS", "Service 1"},
    start1 = {":BUTTONS", "1 Player Start"}, start2 = {":BUTTONS", "2 Players Start"},
    p1_left = {":P1", "P1 Left"}, p1_right = {":P1", "P1 Right"}, p1_button = {":BUTTONS", "P1 Button 1"},
    p2_left = {":P2", "P2 Left"}, p2_right = {":P2", "P2 Right"}, p2_button = {":BUTTONS", "P2 Button 1"},
    -- The cabinet's Service Mode switch (bit 3 of the 56XX DSW0 port, not on the SW1/SW2 DIP
    -- banks): a toggle, so it is set through user_value (active low) and the game sees it from
    -- the next port read, one frame sooner than a button set with set_value.
    service_mode = {":DSW0", "Service Mode"},
}
local fields = {}
for name, where in pairs(BUTTONS) do
    local port = machine.ioport.ports[where[1]]
    local field = port and port.fields[where[2]]
    if not field then fail("no input field " .. where[1] .. " " .. where[2]) end
    fields[name] = field
end

local function lines(variable)
    local name = os.getenv(variable)
    if not name or name == "" then return nil end
    local file, err = io.open(name, "r")
    if not file then fail("cannot open " .. name .. ": " .. tostring(err)) end
    local result = {}
    for line in file:lines() do
        line = line:gsub("#.*", "")
        local words = {}
        for word in line:gmatch("%S+") do words[#words + 1] = word end
        if #words > 0 then result[#result + 1] = words end
    end
    file:close()
    return result
end

local events_out = nil
if os.getenv("MAPPY_EVENTS_OUT") and os.getenv("MAPPY_EVENTS_OUT") ~= "" then
    local err
    events_out, err = io.open(os.getenv("MAPPY_EVENTS_OUT"), "w")
    if not events_out then fail("cannot open MAPPY_EVENTS_OUT: " .. tostring(err)) end
end
local held = {}

local pokes = {}   -- callback index -> {{addr, val}, ...}
for part in (os.getenv("MAPPY_POKE") or ""):gmatch("[^;]+") do
    local f_s, rest = part:match("^%s*(%d+):(.+)$")
    local f = math.tointeger(tonumber(f_s or ""))
    if not f or f < 1 then fail("bad MAPPY_POKE entry: " .. part) end
    pokes[f - 1] = pokes[f - 1] or {}
    for item in rest:gmatch("[^,]+") do
        local a, v = item:match("^%s*(%x+)=(%x+)%s*$")
        if not a or tonumber(a, 16) > 0xffff or tonumber(v, 16) > 0xff then fail("bad MAPPY_POKE item: " .. item) end
        table.insert(pokes[f - 1], {tonumber(a, 16), tonumber(v, 16)})
    end
end

local sound_triggers = {}
if os.getenv("MAPPY_SOUND_TRIGGER") and os.getenv("MAPPY_SOUND_TRIGGER") ~= "" then
    for item in os.getenv("MAPPY_SOUND_TRIGGER"):gmatch("[^,]+") do
        local f_s, a_s, v_s = item:match("^%s*(%d+):([%da-fA-F]+):([%da-fA-F]+)%s*$")
        local tf = math.tointeger(tonumber(f_s))
        local ta = math.tointeger(tonumber(a_s, 16))
        local tv = math.tointeger(tonumber(v_s, 16))
        if not tf or not ta or not tv then
            fail("bad MAPPY_SOUND_TRIGGER (expected comma-separated FRAME:ADDR_HEX:VAL_HEX)")
        end
        sound_triggers[#sound_triggers + 1] = {frame = tf, addr = ta, val = tv}
    end
end

-- Set a button now (callback `index`, or start-up when index is nil); it takes
-- effect from frame index + 2.
local function apply(button, down, index)
    local field = fields[button]
    if not field then fail("unknown button " .. tostring(button)) end
    if (held[button] or false) == down then
        fail(string.format("%s %s while already %s", button, down and "press" or "release",
                           down and "pressed" or "released"))
    end
    held[button] = down
    if button == "service_mode" then
        field.user_value = down and 0 or field.defvalue
    else
        field:set_value(down and 1 or 0)
    end
    if events_out then
        events_out:write(string.format("%d %s %s\n", index and index + 2 or 1, button,
                                       down and "press" or "release"))
    end
end

-- Fixed events: callback -> list of {button, down}
local scheduled = {}
for _, words in ipairs(lines("MAPPY_INPUT") or {}) do
    local frame, button, action = math.tointeger(tonumber(words[1])), words[2], words[3]
    if not frame or frame < 0 or not fields[button] or (action ~= "press" and action ~= "release") then
        fail("bad input event: " .. table.concat(words, " "))
    end
    local at = frame >= 2 and frame - 2 or -1
    scheduled[at] = scheduled[at] or {}
    table.insert(scheduled[at], {button, action == "press"})
end
for _, event in ipairs(scheduled[-1] or {}) do apply(event[1], event[2], nil) end

local detectors = {}
for _, words in ipairs(lines("MAPPY_SITUATIONS") or {}) do
    local x, y, w, h = tonumber(words[2]), tonumber(words[3]), tonumber(words[4]), tonumber(words[5])
    if not h or x < 0 or y < 0 or x + w > WIDTH or y + h > HEIGHT then
        fail("bad situation: " .. table.concat(words, " "))
    end
    detectors[words[1]] = {x = x, y = y, w = w, h = h, hash = words[6]:lower()}
end

local function fnv(pixels, d)
    local hash = -3750763034362895579  -- 0xcbf29ce484222325
    for row = d.y, d.y + d.h - 1 do
        local start = 4 * (row * WIDTH + d.x) + 1
        for i = start, start + 4 * d.w - 1 do
            hash = (hash ~ pixels:byte(i)) * 1099511628211  -- 0x100000001b3, wraps at 64 bits
        end
    end
    return string.format("%016x", hash)
end

local function seen(name, pixels)
    local d = detectors[name]
    if not d then fail("unknown situation " .. tostring(name)) end
    return fnv(pixels, d) == d.hash
end

local plan = lines("MAPPY_PLAN") or {}  -- scripted-play instructions
local step = 1  -- the next instruction to run
local wait_left, waiting_since = nil, nil

-- Run scripted-play instructions in callback `index`, seeing the raster of frame index - 1.
local function play(index, pixels)
    while step <= #plan do
        local words = plan[step]
        if words[1] == "down" or words[1] == "up" then
            apply(words[2], words[1] == "down", index)
            step = step + 1
        elseif words[1] == "wait" then
            wait_left = wait_left or math.tointeger(tonumber(words[2]))
            if wait_left > 0 then wait_left = wait_left - 1; return end
            wait_left = nil
            step = step + 1
        elseif words[1] == "until" then
            waiting_since = waiting_since or index
            local name, want = words[2], true
            if name:sub(1, 1) == "!" then name, want = name:sub(2), false end
            if pixels and seen(name, pixels) == want then
                waiting_since = nil
                step = step + 1
            elseif index - waiting_since >= math.tointeger(tonumber(words[3])) then
                fail(string.format("situation %s not seen within %s frames (step %d)", words[2], words[3], step))
            else
                return
            end
        else
            fail("bad plan instruction: " .. table.concat(words, " "))
        end
    end
end

local stop_name, stop_count = nil, nil
if os.getenv("MAPPY_STOP") and os.getenv("MAPPY_STOP") ~= "" then
    stop_name, stop_count = os.getenv("MAPPY_STOP"):match("^(%S+)%s+(%d+)$")
    stop_count = math.tointeger(tonumber(stop_count))
    if not stop_name or not detectors[stop_name] or stop_count < 1 then fail("bad MAPPY_STOP") end
end
local stop_starts, stop_was = 0, false
local out, open_error = io.open(path, "wb")
if not out then fail("cannot open " .. path .. ": " .. tostring(open_error)) end

-- Whole seconds and attoseconds of k frame periods, without 64-bit overflow.
local function frames_to_time(k)
    local high = k * (period // GIGA)       -- in units of 1e9 attoseconds
    local low = k * (period % GIGA)
    local rest = (high % GIGA) * GIGA + low
    return high // GIGA + rest // ATTO, rest % ATTO
end

local function frame_number()
    local number = screen.frame_number  -- a method in mame0289, a property later
    if type(number) == "function" then number = screen:frame_number() end
    return number
end

local rasters = {}    -- frame -> raster string, until written
local pcm = {}        -- frame -> array of integer samples, until written
local received = 0    -- samples received so far; the next one has this index
local next_frame = 0  -- next record to write
local callbacks = 0
local done = false

local function finish()
    if plan and step <= #plan then
        fail(string.format("the recording ended at frame %d while step %d (%s) had not run",
                           frames - 1, step, table.concat(plan[step], " ")))
    end
    done = true
    if events_out then events_out:close() end
    local ok, err = out:close()
    if not ok then fail("close failed: " .. tostring(err)) end
    machine:exit()
end

local function flush()
    local function heard(frame) return not audio or received >= SAMPLES * (frame + 1) end
    while not done and next_frame < first do  -- frames before MAPPY_FROM are not written
        if not rasters[next_frame] or not heard(next_frame) then return end
        rasters[next_frame], pcm[next_frame] = nil, nil
        next_frame = next_frame + 1
    end
    while not done and rasters[next_frame] and heard(next_frame) do
        local frame = next_frame
        local header = string.pack("<c4I4I8I8I8I4I4", MAGIC, VERSION, frame,
                                   CLOCKS_PER_FRAME * (frame + 1), CLOCKS_PER_FRAME * frame,
                                   audio and SAMPLE_RATE or 0, audio and SAMPLES or 0)
        local sound = audio and string.pack(PCM_FORMAT, table.unpack(pcm[frame])) or ""
        local ok, err = out:write(header, rasters[frame], sound)
        if not ok then fail("write failed at frame " .. frame .. ": " .. tostring(err)) end
        rasters[frame], pcm[frame] = nil, nil
        next_frame = frame + 1
        if next_frame == frames then finish() end
    end
    -- A stop situation can lower `frames` after the last record was written.
    if not done and next_frame >= frames then finish() end
end

-- Check that callback `index` falls exactly on VBlank `index`.
local function check_vblank(index)
    local time = machine.time
    local seconds, attoseconds = frames_to_time(index + 1)
    if time.seconds ~= seconds or time.attoseconds ~= attoseconds then
        fail(string.format("callback %d at %d s + %d as, expected %d s + %d as",
                           index, time.seconds, time.attoseconds, seconds, attoseconds))
    end
    if frame_number() ~= index then
        fail(string.format("callback %d sees screen frame number %d", index, frame_number()))
    end
end

local function on_frame()
    local index = callbacks
    callbacks = callbacks + 1
    check_vblank(index)
    local pixels = nil
    if index >= 1 and index <= frames then
        local width, height
        pixels, width, height = screen:pixels()
        if width ~= WIDTH or height ~= HEIGHT or #pixels ~= WIDTH * HEIGHT * 4 then
            fail(string.format("frame %d: screen is %dx%d with %d bytes",
                               index - 1, width, height, #pixels))
        end
        local frame = index - 1
        if stop_name then
            local now = seen(stop_name, pixels)
            if now and not stop_was then
                stop_starts = stop_starts + 1
                if stop_starts == stop_count then frames = frame end  -- end just before it
            end
            stop_was = now
        end
        if frame < frames then rasters[frame] = pixels end
    end
    if frames == 0 then fail("stop situation seen at frame 0") end
    if index < frames then
        for _, event in ipairs(scheduled[index] or {}) do apply(event[1], event[2], index) end
        for _, trig in ipairs(sound_triggers) do
            if index == trig.frame then
                local cpu = machine.devices[":maincpu"]
                if not cpu then fail("no :maincpu for MAPPY_SOUND_TRIGGER") end
                cpu.spaces["program"]:write_u8(trig.addr, trig.val)
            end
        end
        if pokes[index] then
            local space = machine.devices[":maincpu"].spaces["program"]
            for _, p in ipairs(pokes[index]) do space:write_u8(p[1], p[2]) end
        end
        play(index, pixels)
    end
    flush()
end

-- Samples received by the end of a sound update at `time`: the update covers
-- every sample up to and including the one at the current time.
local function samples_by(time)
    return time.seconds * SAMPLE_RATE + (time.attoseconds // 1000000) * SAMPLE_RATE // GIGA // 1000 + 1
end

local function on_sound(data)
    local channels = data[":namco"]
    if not channels or #channels ~= 1 then fail("sound update without one :namco channel") end
    local samples = channels[1]
    for i = 1, #samples do
        local index = received + i - 1
        local frame = index // SAMPLES
        if frame < frames and frame >= next_frame then
            local value = math.tointeger(samples[i] * SCALE)
            if not value or value < -32768 or value > 32767 then
                fail(string.format("sample %d is %.17g, not a 16-bit multiple of 1/%d",
                                   index, samples[i], SCALE))
            end
            local bucket = pcm[frame]
            if not bucket then bucket = {}; pcm[frame] = bucket end
            bucket[index - frame * SAMPLES + 1] = value
        end
    end
    received = received + #samples
    local expected = samples_by(machine.time)
    if received ~= expected then
        fail(string.format("%d samples by %d s + %d as, expected %d", received,
                           machine.time.seconds, machine.time.attoseconds, expected))
    end
    flush()
end

local function guarded(callback)
    return function (...)
        if done then return end
        local ok, err = pcall(callback, ...)
        if not ok then fail(tostring(err)) end  -- never keep running after an error
    end
end

if audio then
    sound.hook = true
    emu.register_sound_update(guarded(on_sound))
end
subscription = emu.add_machine_frame_notifier(guarded(on_frame))
