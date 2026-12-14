-- Headless MAME debugger and memory probe for studying the Mappy ROM and RAM.
-- Invoked by tools/rom-probe.py with -debug -debugger none -autoboot_script tools/mame/probe.lua.
--
-- Frame timing matches tools/mame/trace.lua:
--   Frame 0 runs from cold boot up to VBlank 0 (callback 0).
--   Frame f (f >= 1) runs from VBlank f - 1 (callback f - 1) up to VBlank f (callback f).
--   Fixed input events for frame F are applied in callback F - 2 (or startup for F <= 1).
--   PROBE_POKE ("FRAME:ADDR=VAL[,ADDR=VAL...][;FRAME:...]", hex ADDR and VAL) writes
--   bytes into the CPU's memory just before frame FRAME runs (callback FRAME - 1).
--   It is for confirming a state-table row from a chosen starting state; the
--   pokes themselves are not recorded by watch mode.
--   If PROBE_VERIFY_RASTER is set, the raster of frame PROBE_VERIFY_FRAME is captured
--   in callback PROBE_VERIFY_FRAME + 1 (after MAME swaps screen bitmaps).
--   PROBE_RASTER_DIR/FROM/TO write the rasters of a frame range the same way.
--   Trace mode with PROBE_TRACE_SEGMENTS ("A-B,C-D,...", ascending, apart by at least one
--   frame) traces each segment to its own file: PROBE_RAW with "{n}" replaced by the
--   segment's index from 0 (tools/coverage-report.py gives named pipes). The trace starts
--   just before frame A runs and stops when frame B ends, as with PROBE_FROM/PROBE_TO.
--   PROBE_TRACE_NOLOOP=1 turns off MAME's folding of repeated loops in the trace.

local WIDTH, HEIGHT = 288, 224

local function fail(message)
    io.stderr:write("probe.lua: " .. message .. "\n")
    io.stderr:flush()
    os.exit(3)
end

local machine = manager.machine
local dbg = machine.debugger
if not dbg then fail("MAME must be started with -debug -debugger none") end
local screen = machine.screens[":screen"]
if not screen then fail("no :screen device") end

local mode = os.getenv("PROBE_MODE") or ""
local cpu_name = os.getenv("PROBE_CPU") or "maincpu"
local cpu_tag = ":" .. cpu_name
local cpu = machine.devices[cpu_tag]
if not cpu then fail("no CPU device " .. cpu_tag) end
local mem = cpu.spaces["program"]
if not mem then fail("no program space on " .. cpu_tag) end
local out_path = os.getenv("PROBE_OUT") or ""

-- Mode 1: Immediate disassembly without advancing frames.
if mode == "dasm" then
    local specs = os.getenv("PROBE_DASM_SPECS") or ""
    if specs == "" then fail("PROBE_DASM_SPECS is empty") end
    for entry in specs:gmatch("[^;]+") do
        local path, addr, len, target = entry:match("^([^,]+),([^,]+),([^,]+),([^,]+)$")
        if not path then fail("bad dasm spec: " .. entry) end
        dbg:command(string.format("dasm %s,%s,%s,1,%s", path, addr, len, target))
    end
    machine:exit()
    return
end

if out_path == "" then fail("PROBE_OUT is required for mode " .. mode) end

-- Optional fixed input events (same button table and timing as trace.lua).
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

local held = {}
local function apply(button, down)
    local field = fields[button]
    if not field then fail("unknown button " .. tostring(button)) end
    held[button] = down
    if button == "service_mode" then
        field.user_value = down and 0 or field.defvalue
    else
        field:set_value(down and 1 or 0)
    end
end

local scheduled = {}
local input_path = os.getenv("PROBE_INPUT") or ""
if input_path ~= "" then
    local f, err = io.open(input_path, "r")
    if not f then fail("cannot open PROBE_INPUT: " .. tostring(err)) end
    for line in f:lines() do
        line = line:gsub("#.*", "")
        local words = {}
        for w in line:gmatch("%S+") do words[#words + 1] = w end
        if #words > 0 then
            local frame, button, action = math.tointeger(tonumber(words[1])), words[2], words[3]
            if not frame or frame < 0 or not fields[button] or (action ~= "press" and action ~= "release") then
                fail("bad input event: " .. table.concat(words, " "))
            end
            local at = frame >= 2 and frame - 2 or -1
            scheduled[at] = scheduled[at] or {}
            table.insert(scheduled[at], {button, action == "press"})
        end
    end
    f:close()
end
for _, event in ipairs(scheduled[-1] or {}) do apply(event[1], event[2]) end

local function parse_ranges(spec)
    local list = {}
    for part in (spec or ""):gmatch("[^,]+") do
        local a, b = part:match("^([0-9a-fA-F]+):([0-9a-fA-F]+)$")
        if a then
            a, b = tonumber(a, 16), tonumber(b, 16)
        else
            a = tonumber(part, 16)
            b = a
        end
        if not a or not b or a < 0 or b < a or b > 0xffff then
            fail("bad address range: " .. part)
        end
        list[#list + 1] = {a, b}
    end
    if #list == 0 then fail("no address ranges given") end
    return list
end

local from_frame = math.tointeger(tonumber(os.getenv("PROBE_FROM") or "0"))
local to_frame = math.tointeger(tonumber(os.getenv("PROBE_TO") or "0"))
if not from_frame or not to_frame or from_frame < 0 or to_frame < from_frame then
    fail("invalid PROBE_FROM / PROBE_TO")
end

local pokes = {}
for part in (os.getenv("PROBE_POKE") or ""):gmatch("[^;]+") do
    local frame_s, list = part:match("^%s*(%d+)%s*:(.+)$")
    local frame = math.tointeger(tonumber(frame_s or ""))
    if not frame or frame < 1 then fail("bad PROBE_POKE entry: " .. part) end
    pokes[frame] = pokes[frame] or {}
    for item in list:gmatch("[^,]+") do
        local a, v = item:match("^%s*([0-9a-fA-F]+)%s*=%s*([0-9a-fA-F]+)%s*$")
        if not a or tonumber(a, 16) > 0xffff or tonumber(v, 16) > 0xff then fail("bad PROBE_POKE item: " .. item) end
        table.insert(pokes[frame], {tonumber(a, 16), tonumber(v, 16)})
    end
end

local verify_raster_path = os.getenv("PROBE_VERIFY_RASTER") or ""
local verify_frame = math.tointeger(tonumber(os.getenv("PROBE_VERIFY_FRAME") or tostring(to_frame)))

local out, open_err = io.open(out_path, "wb")
if not out then fail("cannot open PROBE_OUT: " .. tostring(open_err)) end

local current_frame = 0
local callbacks = 0
local done = false
local taps = {}  -- keep references alive until finished

-- State for watch mode
local watch_op = os.getenv("PROBE_WATCH_OP") or "w"
local watch_ranges = mode == "watch" and parse_ranges(os.getenv("PROBE_RANGES")) or nil
local max_events = math.tointeger(tonumber(os.getenv("PROBE_MAX_EVENTS") or "2000"))
local event_count = 0
local summary = {}  -- key -> {op, pc, addr, count, first_frame, last_frame, first_val, last_val}
local events = {}
local watch_installed = false

local poking = false
local function record_access(op, offset, val)
    if poking then return end
    if current_frame < from_frame or current_frame > to_frame then return end
    local pc = cpu.state["CURPC"].value
    local sp = cpu.state["S"].value
    local key = string.format("%s:%04X:%04X", op, pc, offset)
    local item = summary[key]
    if not item then
        item = {
            op = op, pc = pc, addr = offset, count = 1,
            first_frame = current_frame, last_frame = current_frame,
            first_val = val, last_val = val, sample_sp = sp,
        }
        summary[key] = item
    else
        item.count = item.count + 1
        item.last_frame = current_frame
        item.last_val = val
    end
    if event_count < max_events then
        event_count = event_count + 1
        events[event_count] = string.format("E\t%d\t%s\t%04X\t%04X\t%02X\t%04X\n",
                                            current_frame, op, pc, offset, val, sp)
    end
end

local function install_watches()
    if watch_installed then return end
    watch_installed = true
    for idx, r in ipairs(watch_ranges) do
        if watch_op == "w" or watch_op == "rw" then
            taps[#taps + 1] = mem:install_write_tap(r[1], r[2], "probe_w_" .. idx, function(offset, data)
                record_access("W", offset, data)
            end)
        end
        if watch_op == "r" or watch_op == "rw" then
            taps[#taps + 1] = mem:install_read_tap(r[1], r[2], "probe_r_" .. idx, function(offset, data)
                record_access("R", offset, data)
            end)
        end
    end
end

local function clear_watches()
    for i = 1, #taps do
        if taps[i].remove then taps[i]:remove() end
        taps[i] = nil
    end
end

-- State for trace mode
local raw_trace_path = os.getenv("PROBE_RAW") or ""
local trace_noloop = (os.getenv("PROBE_TRACE_NOLOOP") or "") == "1"
local trace_active = false
local function start_trace(segment)
    if trace_active then return end
    if raw_trace_path == "" then fail("PROBE_RAW is required for trace mode") end
    local path = raw_trace_path
    if segment ~= nil then path = path:gsub("{n}", tostring(segment)) end
    dbg:command(string.format("trace %s,%s%s", path, cpu_name, trace_noloop and ",noloop" or ""))
    trace_active = true
end
local function stop_trace()
    if not trace_active then return end
    dbg:command(string.format("trace off,%s", cpu_name))
    trace_active = false
end

-- Trace segments (PROBE_TRACE_SEGMENTS): {a, b} in order; they set from_frame and to_frame.
local trace_segments = nil
local segments_spec = os.getenv("PROBE_TRACE_SEGMENTS") or ""
if mode == "trace" and segments_spec ~= "" then
    trace_segments = {}
    local last = -2
    for item in segments_spec:gmatch("[^,]+") do
        local a, b = item:match("^(%d+)-(%d+)$")
        a, b = math.tointeger(tonumber(a)), math.tointeger(tonumber(b))
        if not a or not b or b < a or a < last + 2 then fail("bad PROBE_TRACE_SEGMENTS item: " .. item) end
        trace_segments[#trace_segments + 1] = {a, b}
        last = b
    end
    if #trace_segments == 0 then fail("PROBE_TRACE_SEGMENTS is empty") end
    from_frame = trace_segments[1][1]
    to_frame = trace_segments[#trace_segments][2]
end

-- State for ram mode
local ram_ranges = mode == "ram" and parse_ranges(os.getenv("PROBE_RANGES")) or nil
local ram_wanted = nil
local ram_step = math.tointeger(tonumber(os.getenv("PROBE_STEP") or "1")) or 1
local frames_spec = os.getenv("PROBE_FRAMES") or ""
if mode == "ram" and frames_spec ~= "" then
    ram_wanted = {}
    local max_f = 0
    for item in frames_spec:gmatch("[^,]+") do
        local f = math.tointeger(tonumber(item))
        if not f or f < 0 then fail("bad frame in PROBE_FRAMES: " .. item) end
        ram_wanted[f] = true
        if f > max_f then max_f = f end
    end
    to_frame = max_f
end

local function dump_ram_for_frame(frame)
    local regs = string.format("REGS\t%d\tPC=%04X\tS=%04X\tU=%04X\tX=%04X\tY=%04X\tD=%04X\tDP=%02X\tCC=%02X\n",
        frame, cpu.state["PC"].value, cpu.state["S"].value, cpu.state["U"].value,
        cpu.state["X"].value, cpu.state["Y"].value, cpu.state["D"].value,
        cpu.state["DP"].value, cpu.state["CC"].value)
    out:write(regs)
    for _, r in ipairs(ram_ranges) do
        local hex = {}
        for addr = r[1], r[2] do
            hex[#hex + 1] = string.format("%02x", mem:read_u8(addr))
        end
        out:write(string.format("RAM\t%d\t%04X\t%04X\t%s\n", frame, r[1], r[2], table.concat(hex)))
    end
end

local stop_callback = to_frame
if verify_raster_path ~= "" and verify_frame + 1 > stop_callback then
    stop_callback = verify_frame + 1
end

-- PROBE_RASTER_DIR (optional): the rasters of frames PROBE_RASTER_FROM..PROBE_RASTER_TO are
-- written there as FRAME.raw (BGRA, 288x224), each taken like the verify raster.
local raster_dir = os.getenv("PROBE_RASTER_DIR") or ""
local raster_from = math.tointeger(tonumber(os.getenv("PROBE_RASTER_FROM") or "0"))
local raster_to = math.tointeger(tonumber(os.getenv("PROBE_RASTER_TO") or "-1"))
if raster_dir ~= "" and raster_to + 1 > stop_callback then
    stop_callback = raster_to + 1
end

local function finish_all()
    if done then return end
    done = true
    if mode == "trace" then
        stop_trace()
        out:write(string.format("TRACE_DONE\t%d\t%d\t%s\n", from_frame, to_frame, cpu_name))
    elseif mode == "watch" then
        clear_watches()
        for _, item in pairs(summary) do
            out:write(string.format("S\t%s\t%04X\t%04X\t%d\t%d\t%d\t%02X\t%02X\t%04X\n",
                item.op, item.pc, item.addr, item.count, item.first_frame, item.last_frame,
                item.first_val, item.last_val, item.sample_sp))
        end
        for i = 1, #events do out:write(events[i]) end
    end
    local ok, err = out:close()
    if not ok then fail("close failed: " .. tostring(err)) end
    machine:exit()
end

-- Activate at frame 0 if requested before starting execution.
if from_frame == 0 then
    if mode == "trace" then start_trace(trace_segments and 0 or nil)
    elseif mode == "watch" then install_watches() end
end

local function on_frame()
    if done then return end
    local index = callbacks
    callbacks = callbacks + 1
    -- index is the VBlank number just reached, which concludes frame `index`.
    local finished_frame = index

    if verify_raster_path ~= "" and index == verify_frame + 1 then
        local pixels, w, h = screen:pixels()
        if w ~= WIDTH or h ~= HEIGHT or #pixels ~= WIDTH * HEIGHT * 4 then
            fail("unexpected screen dimensions")
        end
        local rf, rerr = io.open(verify_raster_path, "wb")
        if not rf then fail("cannot write PROBE_VERIFY_RASTER: " .. tostring(rerr)) end
        rf:write(pixels)
        rf:close()
    end

    if raster_dir ~= "" and index >= raster_from + 1 and index <= raster_to + 1 then
        local pixels = screen:pixels()
        local rf, rerr = io.open(string.format("%s/%d.raw", raster_dir, index - 1), "wb")
        if not rf then fail("cannot write a raster to PROBE_RASTER_DIR: " .. tostring(rerr)) end
        rf:write(pixels)
        rf:close()
    end

    if mode == "ram" then
        local take = false
        if ram_wanted then
            take = ram_wanted[finished_frame] == true
        elseif finished_frame >= from_frame and finished_frame <= to_frame then
            take = ((finished_frame - from_frame) % ram_step) == 0
        end
        if take then dump_ram_for_frame(finished_frame) end
    end

    if trace_segments then
        for _, seg in ipairs(trace_segments) do
            if finished_frame == seg[2] then stop_trace() end
        end
    elseif finished_frame == to_frame then
        if mode == "trace" then stop_trace()
        elseif mode == "watch" then clear_watches() end
    end

    if index >= stop_callback then
        finish_all()
        return
    end

    -- Prepare for frame `index + 1`.
    current_frame = index + 1
    for _, event in ipairs(scheduled[index] or {}) do apply(event[1], event[2]) end
    if pokes[current_frame] then
        poking = true
        for _, p in ipairs(pokes[current_frame]) do mem:write_u8(p[1], p[2]) end
        poking = false
    end
    if trace_segments then
        for i, seg in ipairs(trace_segments) do
            if current_frame == seg[1] and seg[1] > 0 then start_trace(i - 1) end
        end
    elseif current_frame == from_frame then
        if mode == "trace" then start_trace()
        elseif mode == "watch" then install_watches() end
    end
end

subscription = emu.add_machine_frame_notifier(function()
    local ok, err = pcall(on_frame)
    if not ok then fail(tostring(err)) end
end)

dbg.execution_state = "run"
