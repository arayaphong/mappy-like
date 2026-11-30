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
-- every frame; docs/mame-master-plan.md (M2) records the check against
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
    done = true
    local ok, err = out:close()
    if not ok then fail("close failed: " .. tostring(err)) end
    machine:exit()
end

local function flush()
    while not done and rasters[next_frame] and received >= SAMPLES * (next_frame + 1) do
        local frame = next_frame
        local header = string.pack("<c4I4I8I8I8I4I4", MAGIC, VERSION, frame,
                                   CLOCKS_PER_FRAME * (frame + 1), CLOCKS_PER_FRAME * frame,
                                   SAMPLE_RATE, SAMPLES)
        local ok, err = out:write(header, rasters[frame], string.pack(PCM_FORMAT, table.unpack(pcm[frame])))
        if not ok then fail("write failed at frame " .. frame .. ": " .. tostring(err)) end
        rasters[frame], pcm[frame] = nil, nil
        next_frame = frame + 1
        if next_frame == frames then finish() end
    end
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
    if index >= 1 and index <= frames then
        local pixels, width, height = screen:pixels()
        if width ~= WIDTH or height ~= HEIGHT or #pixels ~= WIDTH * HEIGHT * 4 then
            fail(string.format("frame %d: screen is %dx%d with %d bytes",
                               index - 1, width, height, #pixels))
        end
        rasters[index - 1] = pixels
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
        if frame < frames then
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

sound.hook = true
emu.register_sound_update(guarded(on_sound))
subscription = emu.add_machine_frame_notifier(guarded(on_frame))
