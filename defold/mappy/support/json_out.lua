-- Pieces of the trace JSON, written as reimpl/src/app/headless_runner.cpp writes them, so the
-- trace tools (tools/intent-check.py, tools/transition-matrix.py) read the same text from both.
-- Each function returns a string; callers concatenate a line field by field.

local format = string.format
local gsub = string.gsub
local floor, abs = math.floor, math.abs

local M = {}

-- write_json_num: three decimals (std::fixed, setprecision(3)), "null" when not finite.
function M.num(v)
	if v ~= v or v == math.huge or v == -math.huge then
		return "null"
	end
	-- LuaJIT's own formatter rounds an exact tie at the fourth decimal away from zero, where the
	-- C library rounds it to even (381.0625 is "381.062" in C++). A tie is a multiple of 1/16, whose
	-- text has at most four decimals, so it is written in full and rounded here.
	local v16 = v * 16.0
	if v16 == floor(v16) and abs(v) < 2^48 then
		local full = format("%.4f", v)
		if full:sub(-1) == "5" then
			local cut = full:sub(1, -2)
			local last = tonumber(cut:sub(-1))
			if last % 2 == 0 then
				return cut
			end
			return format("%.3f", v + (v > 0 and 0.0005 or -0.0005))
		end
	end
	return format("%.3f", v)
end

-- An integer field (C++ int / size_t).
function M.int(v)
	return format("%d", v)
end

function M.bool(v)
	return v and "true" or "false"
end

-- write_json_str: '"' and '\' escaped, control characters below 0x20 become a space.
function M.str(s)
	s = gsub(s, '[%c"\\]', function(c)
		if c == '"' or c == "\\" then
			return "\\" .. c
		end
		if c:byte() < 0x20 then
			return " "
		end
		return c
	end)
	return '"' .. s .. '"'
end

return M
