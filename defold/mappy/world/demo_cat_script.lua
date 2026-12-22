-- Port of reimpl/src/world/demo_cat_script.hpp / demo_cat_script.cpp: the recorded side choices
-- of the demo cats. Decisions are "floor", "rise" or "resume".

local files = require "mappy.support.files"

local DemoCatScript = {}
DemoCatScript.__index = DemoCatScript

function DemoCatScript.new()
	return setmetatable({ sides_ = {}, recorded_sides_ = {}, decision_count_ = 0, used_count_ = 0, any_ = false },
		DemoCatScript)
end

local function key(kind, slot, decision)
	return kind .. ":" .. slot .. ":" .. decision
end

-- Queues: {items..., head = 1}.
local function copy_queues(src)
	local dst = {}
	for k, q in pairs(src) do -- keyed lookups only: order does not matter
		local c = { head = q.head }
		for i = 1, #q do
			c[i] = q[i]
		end
		dst[k] = c
	end
	return dst
end

-- A minimal istream over one line: words split at whitespace, ints read as operator>> does.
local function reader(line)
	local pos = 1
	local r = {}
	function r.word()
		local s, e = line:find("%S+", pos)
		if not s then
			pos = #line + 1
			return nil
		end
		pos = e + 1
		return line:sub(s, e)
	end
	function r.int()
		local s, e = line:find("^%s*[+-]?%d+", pos)
		if not s then
			return nil
		end
		local v = tonumber((line:sub(s, e):gsub("%s", "")))
		pos = e + 1
		return v
	end
	return r
end

-- Returns true, or false and the error text.
function DemoCatScript:load(path)
	self.sides_ = {}
	self.decision_count_ = 0
	self.used_count_ = 0
	local f = files.open(path, "r")
	if not f then
		return false, "Failed to open demo cat script: " .. path
	end
	local any = false
	local line_no = 0
	for raw in f:lines() do
		line_no = line_no + 1
		local line = raw
		local hash = line:find("#", 1, true)
		if hash then
			line = line:sub(1, hash - 1)
		end
		local r = reader(line)
		local actor = r.word()
		if actor then
			local slot = r.int()
			local decision_name = slot and r.word()
			local side_name = decision_name and r.word()
			local at = side_name and r.word()
			if not at then
				f:close()
				return false, "Malformed demo cat script line " .. line_no
			end
			local meowky = actor == "M"
			local goro = actor == "G"
			local valid_slot = (meowky and slot >= 0 and slot < 3) or (goro and slot == 0)
			local valid_side = side_name == "L" or side_name == "R"
			if (not meowky and not goro) or not valid_slot or not valid_side or #at < 2 or at:sub(1, 1) ~= "@" then
				f:close()
				return false, "Malformed demo cat script line " .. line_no
			end
			local decision
			if decision_name == "FLOOR" and meowky then
				decision = "floor"
			elseif decision_name == "RISE" then
				decision = "rise"
			elseif decision_name == "RESUME" and goro then
				decision = "resume"
			else
				f:close()
				return false, "Malformed demo cat decision on line " .. line_no
			end
			-- std::stoll: optional spaces and sign, then digits (the rest ignored).
			local num = at:sub(2):match("^%s*([+-]?%d+)")
			if not num or tonumber(num) < 0 then
				f:close()
				return false, "Malformed demo cat step on line " .. line_no
			end
			local k = key(goro and 1 or 0, slot, decision)
			local q = self.sides_[k]
			if not q then
				q = { head = 1 }
				self.sides_[k] = q
			end
			q[#q + 1] = (side_name == "L") and -1 or 1
			any = true
			self.decision_count_ = self.decision_count_ + 1
		end
	end
	f:close()
	if not any then
		return false, "No decisions loaded from " .. path
	end
	self.recorded_sides_ = copy_queues(self.sides_)
	return true
end

function DemoCatScript:reset()
	self.sides_ = copy_queues(self.recorded_sides_)
	self.used_count_ = 0
end

local function pop(self, k)
	local q = self.sides_[k]
	if not q or q.head > #q then
		return nil
	end
	local side = q[q.head]
	q.head = q.head + 1
	self.used_count_ = self.used_count_ + 1
	return side
end

-- Return the side (-1 / 1), or nil when none is left.
function DemoCatScript:meowky_next_side(slot, decision)
	return pop(self, key(0, slot, decision))
end

function DemoCatScript:goro_next_side(decision)
	return pop(self, key(1, 0, decision))
end

function DemoCatScript:unused_decision_count()
	return self.decision_count_ - self.used_count_
end

return DemoCatScript
