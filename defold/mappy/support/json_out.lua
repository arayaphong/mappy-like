-- Pieces of the trace JSON, written as reimpl/src/app/headless_runner.cpp writes them, so the
-- trace tools (tools/intent-check.py, tools/transition-matrix.py) read the same text from both.
-- Each function returns a string; callers concatenate a line field by field.

local format = string.format
local gsub = string.gsub

local M = {}

-- write_json_num: three decimals (std::fixed, setprecision(3)), "null" when not finite.
function M.num(v)
	if v ~= v or v == math.huge or v == -math.huge then
		return "null"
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
