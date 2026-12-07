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
-- inputs set in callback `index` are the input-file events of frame `index + 2`.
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
local next_id = 0
local function new_state_name()
    next_id = next_id + 1
    return "n" .. next_id
end
local function state_saved(name)
    local f = io.open(STATES .. name .. ".sta", "rb")
    if f then f:close() return true end
    return false
end
local function drop_state(name) os.remove(STATES .. name .. ".sta") end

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
local function value(start_lives, start_round)
    local d, out = deaths(start_lives)
    if out and rd(0x2030) == 0 then return nil end      -- the last life: game over
    if rd(0x1402) == 0xA0 then return nil end
    local taken, dist = items()
    local round = rd(0x2031)
    return score() + 1500 * taken + 100000 * (round - start_round) - 4 * dist - DEATH * d
end

-- Search state.
local index = 0                -- callbacks so far (= last frame concluded)
local phase = "prefix"
local beam, children, tasks = {}, {}, {}
local task, task_end = nil, 0
local pending = nil            -- a child whose state file is being written
old_beam = nil
local step = 0
local start_lives, start_round = 0, 0

local function set_action(a, k)
    fields.left:set_value((a == "L" or a == "BL") and 1 or 0)
    fields.right:set_value((a == "R" or a == "BR") and 1 or 0)
    fields.button:set_value((a:sub(1, 1) == "B" and k < 4) and 1 or 0)
end

local function key_of(node)
    return string.format("%d:%d:%d:%d:%d", node.x // KEY_PX, node.y // KEY_PX, node.state, node.taken, node.round)
end

local function write_result(node, why)
    local f = io.open(OUT, "w")
    f:write(string.format("start %d seg %d\n", START, SEG))
    for _, a in ipairs(node.path) do f:write(a, "\n") end
    f:write(string.format("end %d score %d reason %s\n", node.frame, node.score, why))
    f:close()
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
        LOG:write(string.format("step %d frame %d value %d score %d taken %d round %d x %d y %d\n",
            step, best.frame, best.value, best.score, best.taken, best.round, best.x, best.y))
        LOG:flush()
        if best.score >= TARGET or step >= MAXSTEP then
            write_result(best, best.score >= TARGET and "target" or "maxstep")
            machine:exit()
            return
        end
        for bi, node in ipairs(beam) do
            for _, a in ipairs(ACTIONS) do tasks[#tasks + 1] = {node = node, action = a, order = bi * 100 + #tasks} end
        end
    end
    task = table.remove(tasks, 1)
    machine:load(task.node.state_name)
    index = task.node.frame
    task_end = index + SEG
    set_action(task.action, 0)
end

local function on_frame()
    if phase == "done" then return end
    index = index + 1
    if phase == "prefix" then
        for _, e in ipairs(prefix[index] or {}) do fields[e[1]]:set_value(e[2] and 1 or 0) end
        if index == START then
            start_lives, start_round = rd(0x2030), rd(0x2031)
            local root = {state_name = new_state_name(), frame = index, path = {}, value = 0, score = score(),
                          taken = 0, round = start_round, x = 0, y = 0, state = 0, order = 0}
            machine:save(root.state_name)
            children = {root}
            pending = root
            phase = "search"
        end
        return
    end
    if pending then
        -- The save is done between timeslices; wait for its file before scheduling a load.
        if not state_saved(pending.state_name) then return end
        pending = nil
        next_task()
        return
    end
    learn_shaft()
    local k = index - task.node.frame
    if index < task_end then
        set_action(task.action, k)
        return
    end
    local v = value(start_lives, start_round)
    if v then
        local path = {}
        for i, a in ipairs(task.node.path) do path[i] = a end
        path[#path + 1] = task.action
        local child = {
            state_name = new_state_name(), frame = index, path = path, value = v, score = score(),
            taken = (items()), round = rd(0x2031), x = rd(0x2001) * 256 + rd(0x2002), y = rd(0x2004),
            state = rd(0x2000), order = task.order,
        }
        machine:save(child.state_name)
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
