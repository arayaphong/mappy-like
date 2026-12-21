-- Port of reimpl/src/world/cat_side_script.hpp / cat_side_script.cpp.
--
-- Side choices for the Meowkies that pick a side at random, from `--cat-choices <path>`, used in
-- order, one list per slot. A line is "<slot> L|R", or "<slot> L|R @<step>" for the side a cat
-- takes when it decides on that step; '#' starts a comment. Without a script, or once a slot's
-- list is used up, the world's own random generator picks.
-- Module state, like the C++ namespace globals.

local M = {}

local kMaxSlots = 16

local g_sides = {} -- [slot + 1] = { first = n, items = {...} }
local g_step_sides = {} -- ["slot:step"] = dir
local g_step = -1

local function clear()
	for i = 1, kMaxSlots do
		g_sides[i] = { first = 1, items = {} }
	end
	g_step_sides = {}
	g_step = -1
end

clear()

-- istream >> int: skips blanks, reads [+-]digits, stops at the first other character.
local function read_int(s, pos)
	local a, b = s:find("^%s*[+-]?%d+", pos)
	if not a then
		return nil, pos
	end
	return tonumber(s:sub(a, b):match("[+-]?%d+")), b + 1
end

-- istream >> std::string: skips blanks, reads up to the next blank.
local function read_word(s, pos)
	local a, b = s:find("^%s*%S+", pos)
	if not a then
		return nil, pos
	end
	return s:sub(a, b):match("%S+"), b + 1
end

-- Returns true, or false and the error text.
function M.load(path)
	clear()
	if path == nil or path == "" then
		return true
	end
	local f = io.open(path, "r")
	if not f then
		return false, "cannot open cat choices file: " .. path
	end
	local line_no = 0
	for raw in f:lines() do
		line_no = line_no + 1
		local line = raw
		local hash = line:find("#", 1, true)
		if hash then
			line = line:sub(1, hash - 1)
		end
		local slot, pos = read_int(line, 1)
		if slot ~= nil then
			local side, at
			side, pos = read_word(line, pos)
			at, pos = read_word(line, pos)
			local has_side = side ~= nil
			local has_at = at ~= nil
			local step = -1
			if has_at then
				-- std::stoll(at.substr(1)): leading integer, else -1.
				local n = (#at > 1 and at:sub(1, 1) == "@") and at:sub(2):match("^%s*([+-]?%d+)") or nil
				step = n and tonumber(n) or -1
			end
			if not has_side or slot < 0 or slot >= kMaxSlots or (side ~= "L" and side ~= "R") or (has_at and step < 0) then
				f:close()
				return false, "bad cat choice at " .. path .. ":" .. line_no ..
					" (expected \"<slot, 0 to 15> L|R [@step]\")"
			end
			local dir = (side == "L") and -1 or 1
			if has_at then
				g_step_sides[slot .. ":" .. step] = dir
			else
				local q = g_sides[slot + 1]
				q.items[#q.items + 1] = dir
			end
		end
	end
	f:close()
	return true
end

-- The next scripted side for a slot (-1 left, +1 right), or nil when none is left.
function M.pop(slot)
	if slot < 0 or slot >= kMaxSlots then
		return nil
	end
	local q = g_sides[slot + 1]
	if q.first > #q.items then
		return nil
	end
	local side = q.items[q.first]
	q.first = q.first + 1
	return side
end

-- The side held for a slot at the current step, or nil.
function M.at_step(slot)
	return g_step_sides[slot .. ":" .. g_step]
end

-- Counts the steps for at_step; the game session calls it once per step, before the step.
function M.advance_step()
	g_step = g_step + 1
end

return M
