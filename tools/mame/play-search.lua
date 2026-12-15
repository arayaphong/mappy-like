-- Deterministic beam search for an input script that plays Mappy well (tools/play-search.py).
-- Invoked with -debug -debugger none -autoboot_script tools/mame/play-search.lua.
--
-- There is no randomness: every node is expanded with the same actions in the same order,
-- children are ranked by a fixed value with ties broken by insertion order, and MAME is
-- deterministic. The search keeps a machine state per node in a state file (machine:save /
-- machine:load, which MAME runs between timeslices and which restore the scheduler time; the
-- in-memory buffer_load does not, and gets slower with every load), so trying an action from
-- a node costs only the frames of one segment.
--
-- Frame and input timing match tools/mame/probe.lua: callback `index` concludes frame `index`;
-- inputs set in callback `index` are the input-file events of frame `index + 2`. A node saved
-- in callback F holds the inputs its own last segment set there; a child segment sets its
-- inputs in callbacks F+1 .. F+SEG (frame k of the segment in callback F+1+k). When a node is
-- loaded its last inputs are set again, so the loaded run and a plain run from power-on get
-- the same inputs on every frame whether or not MAME's state file carries them.
--
-- Environment:
--   SEARCH_PREFIX   input file played before the search (coin and start), may be empty
--   SEARCH_START    callback index where the search starts (after the prefix)
--   SEARCH_TARGET   stop when the score (in points) reaches this and Mappy is playing
--   SEARCH_MAXSTEP  give up after this many segments
--   SEARCH_SEG      frames per segment
--   SEARCH_BEAM     nodes kept per step
--   SEARCH_ACTIONS  comma list of actions: N (nothing), L, R, B (door button), BL, BR
--   SEARCH_OUT      result file: one line per segment action, then "end" with the frame
--   SEARCH_LOG      progress log
--   SEARCH_STATES   MAME's -state_directory (state files are deleted once their node is dropped)
--   SEARCH_POKE     optional RAM pokes before the search, "FRAME:ADDR=VAL[,..][;FRAME:..]" (hex),
--                   written just before frame FRAME runs (callback FRAME - 1) as PROBE_POKE in
--                   tools/mame/probe.lua; every FRAME must be at most SEARCH_START
--   SEARCH_GOALS    optional coverage goals, one per line: ID PC CONDITION (a debugger breakpoint
--                   condition, 1 for any pass). A goal counts the first time a node's path runs it;
--                   each goal on a node's path adds SEARCH_GOAL_W to its value.
--   SEARCH_GOAL_W   value of one goal (default 50000)
--   SEARCH_STALL    with goals: stop after this many steps without a new goal (0: never)
--   SEARCH_GOALS_OUT  with goals: one line per goal found: "goal ID frame F path A,B,..."
--
-- Goals are breakpoints whose action counts the hit in the debugger variable temp0, prints
-- "G<id> <count>" and goes on. The console log is read back each frame down to the last count
-- seen (it drops old lines when full). Breakpoints are not part of a state file, so the hits are
-- given to the run they belong to: frames F+2 .. F+SEG of a child segment from node F go to
-- that child; frame F+1 is the same for every child of node F (its inputs were set in callback
-- F), and it is run once right after node F is saved, so its hits go to node F itself. The
-- frame after a load, which may also hold a slice of the old run, is not counted. A goal found
-- is cleared, so it prints no more.

local machine = manager.machine
local dbg = machine.debugger
local function fail(msg)
    io.stderr:write("play-search.lua: " .. msg .. "\n")
    machine:exit()
    error(msg)
end
local cpu = machine.devices[":maincpu"]
local mem = cpu.spaces["program"]

local fields = {
    coin1 = machine.ioport.ports[":COINS"].fields["Coin 1"],
    start1 = machine.ioport.ports[":BUTTONS"].fields["1 Player Start"],
    left = machine.ioport.ports[":P1"].fields["P1 Left"],
    right = machine.ioport.ports[":P1"].fields["P1 Right"],
    button = machine.ioport.ports[":BUTTONS"].fields["P1 Button 1"],
}

local function env_int(name, default)
    local v = tonumber(os.getenv(name) or "")
    return v and math.tointeger(v) or default
end
local START = env_int("SEARCH_START", 1300)
local TARGET = env_int("SEARCH_TARGET", 10330)
local MAXSTEP = env_int("SEARCH_MAXSTEP", 2000)
local SEG = env_int("SEARCH_SEG", 12)
local BEAM = env_int("SEARCH_BEAM", 10)
local KEY_PX = env_int("SEARCH_KEY_PX", 8)   -- kept nodes differ by at least this in x or y
local ACTIONS = {}
for a in (os.getenv("SEARCH_ACTIONS") or "N,L,R,B,BL,BR"):gmatch("[^,]+") do ACTIONS[#ACTIONS + 1] = a end
local OUT = os.getenv("SEARCH_OUT") or fail("SEARCH_OUT is required")
local LOG = io.open(os.getenv("SEARCH_LOG") or "/dev/null", "w")
local STATES = (os.getenv("SEARCH_STATES") or fail("SEARCH_STATES is required")) .. "/mappy/"
local GOALS_PATH = os.getenv("SEARCH_GOALS") or ""
local GOAL_W = env_int("SEARCH_GOAL_W", 50000)
local STALL = env_int("SEARCH_STALL", 0)
local GOALS_OUT = os.getenv("SEARCH_GOALS_OUT")
local goals, goal_count = {}, 0   -- id -> breakpoint number
local found, found_count, found_step = {}, 0, 0   -- id -> {frame, path}
local hit_seq = 0
local function set_goals()
    if GOALS_PATH == "" then return end
    for line in io.lines(GOALS_PATH) do
        local id, pc, cond = line:match("^(%d+)%s+(%x+)%s+(.-)%s*$")
        if id then
            dbg:command(string.format('bpset %s,%s,{temp0=temp0+1;printf "G%s %%d",temp0;go}', pc, cond, id))
            local log = dbg.consolelog
            local n = (log[#log] or ""):match("^Breakpoint (%x+) set")
            if not n then fail("bpset for goal " .. id .. " failed: " .. tostring(log[#log])) end
            goals[tonumber(id)] = n
            goal_count = goal_count + 1
        end
    end
end
local function read_hits()
    if goal_count == 0 then return nil end
    local log = dbg.consolelog
    local ids, last = nil, hit_seq
    for i = #log, 1, -1 do
        local id, seq = log[i]:match("^G(%d+) (%d+)$")
        if seq then
            seq = tonumber(seq)
            if seq <= last then break end
            if seq > hit_seq then hit_seq = seq end
            ids = ids or {}
            ids[#ids + 1] = tonumber(id)
        end
    end
    return ids
end
local function copy_path(path, extra)
    local p = {}
    for i, a in ipairs(path) do p[i] = a end
    if extra then p[#p + 1] = extra end
    return p
end
local step = 0
-- Record the goals in ids (not found before) as found by `path`; returns how many were new.
local function credit(ids, path, frame)
    local new = 0
    for _, id in ipairs(ids or {}) do
        if goals[id] and not found[id] then
            found[id] = {frame = frame, path = path}
            found_count, found_step, new = found_count + 1, step, new + 1
            dbg:command("bpclear " .. goals[id])
        end
    end
    return new
end
local next_id = 0
local root_name = nil      -- declared before drop_state, which must see it
local function new_state_name()
    next_id = next_id + 1
    return "n" .. next_id
end
local function state_saved(name)
    local f = io.open(STATES .. name .. ".sta", "rb")
    if f then f:close() return true end
    return false
end
local function drop_state(name)
    if name ~= root_name then os.remove(STATES .. name .. ".sta") end  -- the root is kept for the verify run
end

-- Prefix inputs (probe.lua format: FRAME BUTTON press|release).
local prefix = {}
local prefix_path = os.getenv("SEARCH_PREFIX") or ""
local prefix_names = {coin1 = "coin1", start1 = "start1", p1_left = "left", p1_right = "right",
                      p1_button = "button"}
if prefix_path ~= "" then
    for line in io.lines(prefix_path) do
        line = line:gsub("#.*", "")
        local frame, button, action = line:match("^%s*(%d+)%s+(%S+)%s+(%S+)")
        if frame then
            local at = tonumber(frame) - 2
            prefix[at] = prefix[at] or {}
            table.insert(prefix[at], {prefix_names[button] or fail("bad button " .. button), action == "press"})
        end
    end
end

local pokes = {}   -- callback index -> {{addr, val}, ...}
for part in (os.getenv("SEARCH_POKE") or ""):gmatch("[^;]+") do
    local f_s, rest = part:match("^%s*(%d+):(.+)$")
    local f = math.tointeger(tonumber(f_s or ""))
    if not f or f < 1 or f > START then fail("bad SEARCH_POKE entry (frame 1..SEARCH_START): " .. part) end
    pokes[f - 1] = pokes[f - 1] or {}
    for item in rest:gmatch("[^,]+") do
        local a, v = item:match("^%s*(%x+)=(%x+)%s*$")
        if not a or tonumber(a, 16) > 0xffff or tonumber(v, 16) > 0xff then fail("bad SEARCH_POKE item: " .. item) end
        table.insert(pokes[f - 1], {tonumber(a, 16), tonumber(v, 16)})
    end
end

-- Game RAM (knowledge/maps/states.yaml).
local function rd(a) return mem:read_u8(a) end
local function bcd(b) return (b >> 4) * 10 + (b & 15) end
local function score()
    return (bcd(rd(0x2036)) * 10000 + bcd(rd(0x2037)) * 100 + bcd(rd(0x2038))) * 10
end
-- Shaft columns, learnt during the search: Mappy's x whenever he falls, bounces or rises
-- (states 5-7). The distance to a good on another floor goes through the nearest known shaft.
local SHAFTS = {}
local function learn_shaft()
    local st = rd(0x2000)
    if st >= 5 and st <= 7 then
        local x = (rd(0x2001) * 256 + rd(0x2002)) // 8 * 8
        SHAFTS[x] = true
    end
end
local function path_dist(mx, my, ix, iy)
    if math.abs(iy - my) <= 4 then return math.abs(ix - mx) end
    local best = nil
    for sx in pairs(SHAFTS) do
        local d = math.abs(mx - sx) + math.abs(iy - my) + math.abs(sx - ix)
        if best == nil or d < best then best = d end
    end
    return best or (math.abs(ix - mx) + 3 * math.abs(iy - my))
end

local function items()
    local taken, best, bx, by, flash = 0, nil, 0, 0, false
    local mx, my = rd(0x2001) * 256 + rd(0x2002), rd(0x2004)
    for k = 0, 9 do
        local base = 0x2040 + k * 9
        local st = rd(base)
        if st ~= 0 then
            taken = taken + 1
        else
            local ix, iy = rd(base + 5) * 256 + rd(base + 6), rd(base + 7)
            local d = path_dist(mx, my, ix, iy)
            local f = rd(base + 3) ~= 0
            if f and not flash then best = nil end  -- a blinking partner completes a pair: go for it
            if (f or not flash) and (best == nil or d < best) then best, bx, by = d, ix, iy end
            if f then flash = true end
        end
        if rd(base + 8) == 0xFF then break end
    end
    return taken, best or 0
end
local DEATH = env_int("SEARCH_DEATH", 30000)  -- value lost per life
local function deaths(start_lives)
    local out = rd(0x2033) ~= 0 or rd(0x1402) == 0x72
    return start_lives - rd(0x2030) + ((out and rd(0x2030) == start_lives) and 1 or 0), out
end
-- Staying in a shaft (bouncing on a trampoline scores 10 a bounce) costs STAY per segment
-- after STAY_FREE segments in a row off the floor, so the search does not farm bounces.
local STAY = env_int("SEARCH_STAY", 400)
local STAY_FREE = env_int("SEARCH_STAY_FREE", 6)
local function value(start_lives, start_round)
    local d, out = deaths(start_lives)
    if out and rd(0x2030) == 0 then return nil end      -- the last life: game over
    if rd(0x1402) == 0xA0 then return nil end
    local taken, dist = items()
    local round = rd(0x2031)
    return score() + 1500 * taken + 100000 * (round - start_round) - 4 * dist - DEATH * d
end

-- Search state.
local index = -1               -- the callback just run; the first is 0, as in probe.lua
local phase = "prefix"
local beam, children, tasks = {}, {}, {}
local task, task_end = nil, 0
local pending = nil            -- a child whose state file is being written
local verify = nil
old_beam = nil
local task_goals = 0           -- goals found by the running task
local start_lives, start_round = 0, 0

CUR = {0, 0, 0}
-- MAME runs a scheduled load or save between timeslices, and later if anonymous timers are
-- pending, so the next frame callback may still belong to the old run. A load is seen to have
-- happened when the emulated time goes back; callbacks before that are skipped.
local load_wait, load_from = false, 0
-- MAME latches the button fields into the input ports once a frame and a load does not undo
-- that latch, so the inputs for a node are set one frame before its load is scheduled
-- (load_next); otherwise the game would see the previous branch's buttons for a frame.
local load_next = nil
function schedule_load(name)
    machine:load(name)
    load_wait, load_from = true, machine.time:as_double()
end
local late_saves = 0
local save_cb = 0

local function ram_hash()
    local h = 0
    for a = 0x1000, 0x27FF do h = (h * 31 + rd(a)) % 4294967291 end
    return h
end

local function set_action(a, k)
    CUR = {(a == "L" or a == "BL") and 1 or 0, (a == "R" or a == "BR") and 1 or 0,
           (a:sub(1, 1) == "B" and k < 4) and 1 or 0}
    fields.left:set_value(CUR[1])
    fields.right:set_value(CUR[2])
    fields.button:set_value(CUR[3])
end

local function key_of(node)
    return string.format("%d:%d:%d:%d:%d", node.x // KEY_PX, node.y // KEY_PX, node.state, node.taken, node.round)
end

local function write_goals()
    if not GOALS_OUT then return end
    local ids = {}
    for id in pairs(found) do ids[#ids + 1] = id end
    table.sort(ids)
    local f = io.open(GOALS_OUT, "w")
    for _, id in ipairs(ids) do
        f:write(string.format("goal %d frame %d path %s\n", id, found[id].frame, table.concat(found[id].path, ",")))
    end
    f:close()
end

local function write_result(node, why)
    local f = io.open(OUT, "w")
    f:write(string.format("start %d seg %d\n", START, SEG))
    for _, a in ipairs(node.path) do f:write(a, "\n") end
    f:write(string.format("end %d score %d reason %s\n", node.frame, node.score, why))
    f:close()
    write_goals()
end

local function next_task()
    if #tasks == 0 then
        -- Rank the children and keep the best BEAM with distinct keys.
        table.sort(children, function(a, b)
            if a.value ~= b.value then return a.value > b.value end
            return a.order < b.order
        end)
        beam = {}
        local seen = {}
        for _, c in ipairs(children) do
            local k = key_of(c)
            if not seen[k] then
                seen[k] = true
                beam[#beam + 1] = c
                if #beam >= BEAM then break end
            end
        end
        local keep = {}
        for _, c in ipairs(beam) do keep[c.state_name] = true end
        for _, c in ipairs(children) do if not keep[c.state_name] then drop_state(c.state_name) end end
        for _, c in ipairs(old_beam or {}) do if not keep[c.state_name] then drop_state(c.state_name) end end
        old_beam = beam
        children = {}
        step = step + 1
        if #beam == 0 then
            LOG:write("every node lost a life at step " .. step .. "\n")
            write_result({path = {}, frame = index, score = 0}, "dead-end")
            machine:exit()
            return
        end
        local best = beam[1]
        LOG:write(string.format("step %d frame %d value %d score %d taken %d round %d x %d y %d state %d goals %d/%d\n",
            step, best.frame, best.value, best.score, best.taken, best.round, best.x, best.y, best.state,
            found_count, goal_count))
        if step % 25 == 0 then write_result(best, "progress") end
        LOG:flush()
        local stalled = goal_count > 0 and ((STALL > 0 and step - found_step >= STALL) or found_count == goal_count)
        if best.score >= TARGET or step >= MAXSTEP or stalled then
            -- Play the found path again in one go from the root (no loads in between) and
            -- check that it reaches the same score: the loads must not change the game.
            verify = {best = best, why = best.score >= TARGET and "target" or (stalled and "goals") or "maxstep"}
            phase = "verify"
            load_next = root_name
            index = START
            set_action("N", SEG - 1)
            return
        end
        for bi, node in ipairs(beam) do
            for _, a in ipairs(ACTIONS) do tasks[#tasks + 1] = {node = node, action = a, order = bi * 100 + #tasks} end
        end
    end
    task = table.remove(tasks, 1)
    task_goals = 0
    load_next = task.node.state_name
    index = task.node.frame
    task_end = index + SEG
    set_action(task.node.last, SEG - 1)
end

local function on_frame()
    if phase == "done" then return end
    index = index + 1
    local hits = read_hits()   -- hits since the last callback: only some frames are counted (see the top)
    if load_next then
        index = index - 1         -- the old run's frame that latched the inputs: it does not count
        schedule_load(load_next)
        load_next = nil
        return
    end
    if load_wait then
        if machine.time:as_double() > load_from + 1e-6 then
            index = index - 1     -- still the old run: this callback does not count
            return
        end
        load_wait = false
    end
    if phase == "prefix" then
        if os.getenv("SEARCH_TRACE") and index % 100 == 0 then
            local h = 0 for a = 0x1000, 0x27FF do h = (h * 31 + rd(a)) % 4294967291 end
            LOG:write("hash " .. index .. " " .. h .. "\n")
        end
        for _, e in ipairs(prefix[index] or {}) do fields[e[1]]:set_value(e[2] and 1 or 0) end
        for _, p in ipairs(pokes[index] or {}) do mem:write_u8(p[1], p[2]) end
        if index == START then
            start_lives, start_round = rd(0x2030), rd(0x2031)
            if os.getenv("SEARCH_TRACE") then
                local h = 0 for a = 0x1000, 0x27FF do h = (h * 31 + rd(a)) % 4294967291 end
                LOG:write("root hash " .. h .. "\n")
            end
            local root = {state_name = new_state_name(), frame = index, path = {}, hashes = {}, value = 0, score = score(), last = "N",
                          taken = 0, round = start_round, x = 0, y = 0, state = 0, order = 0}
            set_goals()
            hit_seq = 0
            machine:save(root.state_name)
            save_cb = index
            root_name = root.state_name
            children = {root}
            pending = root
            phase = "search"
        end
        return
    end
    if phase == "verify" then
        local i = (index - START - 1) // SEG
        local path = verify.best.path
        if i < #path then
            set_action(path[i + 1], (index - START - 1) % SEG)
        end
        if os.getenv("SEARCH_TRACE") then
            TRACEF = TRACEF or io.open(os.getenv("SEARCH_TRACE"), "w")
            TRACEF:write(string.format("%d %d %d %d\n", index, CUR[1], CUR[2], CUR[3]))
        end
        if (index - START) % SEG == 0 and index > START then
            local n = (index - START) // SEG
            local h = ram_hash()
            if h ~= verify.best.hashes[n] and not verify.split then
                verify.split = n
                LOG:write(string.format("verify: RAM first differs from the search after segment %d (frame %d)\n", n, index))
                if verify.best.dump and tonumber(os.getenv("SEARCH_DUMP_DEPTH")) == n then
                    for a = 0x1000, 0x27FF do
                        if rd(a) ~= verify.best.dump[a] then
                            LOG:write(string.format("  %04X search %02X plain %02X\n", a, verify.best.dump[a], rd(a)))
                        end
                    end
                end
            end
        end
        if index == verify.best.frame then
            local again = score()
            LOG:write(string.format("verify: plain run of the path from the root: score %d (search %d); "
                .. "saves written later than the next frame: %d\n", again, verify.best.score, late_saves))
            write_result(verify.best, again == verify.best.score and verify.why or "verify-failed")
            machine:exit()
        end
        return
    end
    if pending then
        if hits and index == save_cb + 1 then
            local new = credit(hits, pending.path, index)
            pending.goals = (pending.goals or 0) + new
            pending.value = pending.value + GOAL_W * new
        end
        -- The save is done between timeslices; wait for its file before scheduling a load.
        if not state_saved(pending.state_name) then return end
        if index ~= save_cb + 1 then late_saves = late_saves + 1 end
        pending = nil
        next_task()
        return
    end
    learn_shaft()
    if hits and index >= task.node.frame + 2 then
        task_goals = task_goals + credit(hits, copy_path(task.node.path, task.action), index)
    end
    set_action(task.action, index - task.node.frame - 1)
    if index < task_end then return end
    local v = value(start_lives, start_round)
    local off_floor = rd(0x2000) >= 3
    local stay = off_floor and (task.node.stay or 0) + 1 or 0
    if v then v = v - STAY * math.max(0, stay - STAY_FREE) end
    local node_goals = (task.node.goals or 0) + task_goals
    if v then v = v + GOAL_W * node_goals end
    if v then
        local path = {}
        local hashes = {}
        for i, a in ipairs(task.node.path) do path[i] = a; hashes[i] = task.node.hashes[i] end
        path[#path + 1] = task.action
        hashes[#hashes + 1] = ram_hash()
        local dump = task.node.dump
        if tonumber(os.getenv("SEARCH_DUMP_DEPTH") or "-1") == #path then
            dump = {}
            for a = 0x1000, 0x27FF do dump[a] = rd(a) end
        end
        local child = {
            state_name = new_state_name(), frame = index, path = path, value = v, score = score(),
            taken = (items()), round = rd(0x2031), x = rd(0x2001) * 256 + rd(0x2002), y = rd(0x2004),
            state = rd(0x2000), order = task.order, last = task.action, hashes = hashes, stay = stay, dump = dump,
            goals = node_goals,
        }
        machine:save(child.state_name)
        save_cb = index
        children[#children + 1] = child
        pending = child
        return
    end
    next_task()
end

SUBSCRIPTION = emu.add_machine_frame_notifier(function()
    local ok, err = pcall(on_frame)
    if not ok then fail(tostring(err)) end
end)
if dbg then dbg.execution_state = "run" end
