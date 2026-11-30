-- Frame trace from the MAME master. Run from cold boot with
-- -autoboot_script tools/mame/trace.lua and these environment variables:
--   MAPPY_FRAMES  number of frames to write (positive)
--   MAPPY_TRACE   path to write to, normally a FIFO the reader created
--
-- Each frame is one MPNF version 2 record, little-endian:
--   40-byte header: magic "MPNF", u32 version 2, u64 frame, u64 raster tick,
--                   u64 audio tick, u32 sample rate, u32 samples in the frame
--   raster: 288 x 224 pixels, 0xAARRGGBB, unrotated, row-major, top to bottom
--   PCM:    `samples` signed 16-bit values (none yet: audio is task M3)
-- Ticks count a 1,536,000 Hz clock from MAME's time zero, which MAME places at
-- the start of VBlank, so VBlank n (counted from zero) is at tick 25,344 (n + 1).
--
-- The machine frame callback runs at the start of each VBlank, after MAME has
-- drawn the frame and swapped its two screen bitmaps, so screen:pixels() then
-- returns the frame drawn at the previous VBlank. The raster of VBlank n is
-- therefore read in the callback of VBlank n + 1, and the script runs one frame
-- past the last record. The screen stays live under -video none, and with
-- frameskip 0 the swap happens every frame; docs/mame-master-plan.md (M2)
-- records the check against snapshots of the frame just drawn.
--
-- On any error the script prints a message and exits with status 3, so a
-- failed or short trace is never mistaken for a normal run.

local MAGIC, VERSION = "MPNF", 2
local WIDTH, HEIGHT = 288, 224
local CLOCKS_PER_FRAME = 25344
local GIGA, ATTO = 1000000000, 1000000000000000000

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

-- Check that callback `index` falls exactly on VBlank `index` and return its tick.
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
    return CLOCKS_PER_FRAME * (index + 1)
end

local callbacks = 0
local pending_tick = nil  -- tick of the VBlank whose raster the next callback reads

local function write_frame(frame, raster_tick)
    local pixels, width, height = screen:pixels()
    if width ~= WIDTH or height ~= HEIGHT or #pixels ~= WIDTH * HEIGHT * 4 then
        fail(string.format("frame %d: screen is %dx%d with %d bytes", frame, width, height, #pixels))
    end
    if string.pack("=I4", 1) ~= string.pack("<I4", 1) then
        fail("big-endian hosts are not supported")  -- pixels() is in host byte order
    end
    local audio_tick = raster_tick - CLOCKS_PER_FRAME
    local ok, err = out:write(string.pack("<c4I4I8I8I8I4I4", MAGIC, VERSION, frame,
                                          raster_tick, audio_tick, 0, 0), pixels)
    if not ok then fail("write failed at frame " .. frame .. ": " .. tostring(err)) end
end

local function on_frame()
    local index = callbacks
    callbacks = callbacks + 1
    if index > frames then return end  -- exit was requested; the trace is closed
    local tick = check_vblank(index)
    if pending_tick then write_frame(index - 1, pending_tick) end
    pending_tick = tick
    if index == frames then
        local ok, err = out:close()
        if not ok then fail("close failed: " .. tostring(err)) end
        machine:exit()
    end
end

subscription = emu.add_machine_frame_notifier(function ()
    local ok, err = pcall(on_frame)
    if not ok then fail(tostring(err)) end  -- never keep running after an error
end)
