-- Reads one MAME instruction trace (a pipe) and tells which task ran each instruction.
--
--   luajit tools/lib/actor-trace.lua PLAN TRACE FIRST_FRAME > OUT
--
-- PLAN lines (hex): "task PC", "branch PC FALL TARGET", "jump PC", "irq PC", "rti PC".
-- The original runs its tasks one after the other from a table, so the task whose first
-- instruction came last owns what follows. The interrupt comes once a frame, between any two
-- instructions: it counts the frames and is left out, so the pair around it stays a pair.
-- OUT lines: "x TASK PC", "e TASK PC+T|F FRAME", "j TASK PC TARGET FRAME" (first frame seen),
-- "stats LINES FRAMES UNPAIRED".
local ffi = require "ffi"
ffi.cdef [[ int open(const char *p, int f); long read(int fd, void *b, size_t n); int close(int fd); ]]

local plan, path, first = arg[1], arg[2], tonumber(arg[3])
local kind = ffi.new("uint8_t[65536]")          -- 1 task, 2 branch, 3 jump, 4 irq, 5 rti
local fall, target = ffi.new("int32_t[65536]"), ffi.new("int32_t[65536]")
local tasks, ids = {}, {}
for line in io.lines(plan) do
	local w, a, b, c = line:match("^(%a+) (%x+) ?(%x*) ?(%x*)")
	a = tonumber(a, 16)
	if w == "task" then
		kind[a] = 1
		tasks[#tasks + 1] = a
		ids[a] = #tasks
	elseif w == "branch" then
		kind[a] = 2
		fall[a], target[a] = tonumber(b, 16), tonumber(c, 16)
	else
		kind[a] = ({ jump = 3, irq = 4, rti = 5 })[w]
	end
end

local n = #tasks + 1
local ran = ffi.new("uint8_t[?]", 65536 * n)
local out = ffi.new("int32_t[?]", 65536 * n * 2)   -- first frame + 1 of an outcome
local jumps = {}
local task, prev, saved, in_irq = 0, -1, -1, false
local frame, lines, unpaired = first, 0, 0

local function step(pc)
	local k = kind[pc]
	if k == 4 then
		in_irq, saved = true, prev
		frame = frame + 1
		return
	end
	if in_irq then
		if k == 5 then in_irq, prev = false, saved end
		return
	end
	if prev >= 0 then
		local pk = kind[prev]
		if pk == 2 then
			local at = (task * 65536 + prev) * 2
			if pc == fall[prev] then
				if out[at] == 0 then out[at] = frame + 1 end
			elseif pc == target[prev] then
				if out[at + 1] == 0 then out[at + 1] = frame + 1 end
			else
				unpaired = unpaired + 1
			end
		elseif pk == 3 then
			local key = ("%04X %04X %04X"):format(tasks[task] or 0, prev, pc)
			if not jumps[key] then jumps[key] = frame end
		end
	end
	if k == 1 then task = ids[pc] end
	ran[task * 65536 + pc] = 1
	prev = pc
end

local fd = ffi.C.open(path, 0)
assert(fd >= 0, "cannot open " .. path)
local SIZE = 1048576
local buf = ffi.new("uint8_t[?]", SIZE)
-- col: hex digits read of this line's address; -1: the rest of the line is skipped.
local col, pc = 0, 0
while true do
	local got = tonumber(ffi.C.read(fd, buf, SIZE))
	if got <= 0 then break end
	for i = 0, got - 1 do
		local c = buf[i]
		if c == 10 then
			col, pc = 0, 0
		elseif col >= 0 then
			local d = -1
			if c >= 48 and c <= 57 then d = c - 48 elseif c >= 65 and c <= 70 then d = c - 55 elseif c >= 97 and c <= 102 then d = c - 87 end
			if d >= 0 and col < 4 then
				pc, col = pc * 16 + d, col + 1
			elseif c == 58 and col == 4 then
				lines = lines + 1
				step(pc)
				col = -1
			elseif not (c == 32 and col == 0) then
				col = -1
			end
		end
	end
end
ffi.C.close(fd)

for t = 0, n - 1 do
	local name = ("%04X"):format(tasks[t] or 0)
	for a = 0, 65535 do
		if ran[t * 65536 + a] == 1 then print(("x %s %04X"):format(name, a)) end
		local at = (t * 65536 + a) * 2
		if out[at] > 0 then print(("e %s %04XF %d"):format(name, a, out[at] - 1)) end
		if out[at + 1] > 0 then print(("e %s %04XT %d"):format(name, a, out[at + 1] - 1)) end
	end
end
for key, at in pairs(jumps) do print("j " .. key .. " " .. at) end
print(("stats %d %d %d"):format(lines, frame - first, unpaired))
