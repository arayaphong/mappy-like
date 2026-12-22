-- Unit tests of mappy/support against values a C++ reference program wrote
-- (tests/check_defold_support.py builds the program and runs these in dmengine_headless).

local numeric = require "mappy.support.numeric"
local Mt19937 = require "mappy.support.mt19937"
local json_out = require "mappy.support.json_out"

local M = {}

local function words(line)
	local out = {}
	for w in line:gmatch("%S+") do
		out[#out + 1] = w
	end
	return out
end

-- Runs every check in the expectation file. Returns (checks, failures list).
function M.run(expect_path)
	local f = assert(io.open(expect_path, "r"))
	local lines = {}
	for line in f:lines() do
		lines[#lines + 1] = line
	end
	f:close()

	local checks, failures = 0, {}
	local function check(ok, what)
		checks = checks + 1
		if not ok and #failures < 50 then
			failures[#failures + 1] = what
		end
	end

	local i = 1
	while i <= #lines do
		local w = words(lines[i])
		local kind = w[1]
		if kind == "mt" then
			local seed, count = tonumber(w[2]), tonumber(w[3])
			local rng = Mt19937.new(seed)
			for k = 1, count do
				local want = tonumber(lines[i + k])
				local got = rng:next()
				check(got == want, string.format("mt seed %d value %d: want %d got %d", seed, k, want, got))
			end
			i = i + count
		elseif kind == "fmt" then
			local x = tonumber(w[2])
			check(json_out.num(x) == w[3], string.format("num(%s): want %s got %s", w[2], w[3], json_out.num(x)))
		elseif kind == "lround" or kind == "round" or kind == "trunc" then
			local x, want = tonumber(w[2]), tonumber(w[3])
			local got = numeric[kind](x)
			check(got == want, string.format("%s(%s): want %s got %s", kind, w[2], w[3], tostring(got)))
		elseif kind == "idiv" or kind == "imod" then
			local a, b, want = tonumber(w[2]), tonumber(w[3]), tonumber(w[4])
			local got = numeric[kind](a, b)
			check(got == want, string.format("%s(%s, %s): want %s got %s", kind, w[2], w[3], w[4], tostring(got)))
		elseif kind == "clamp" then
			local v, lo, hi, want = tonumber(w[2]), tonumber(w[3]), tonumber(w[4]), tonumber(w[5])
			local got = numeric.clamp(v, lo, hi)
			check(got == want, string.format("clamp(%s, %s, %s): want %s got %s", w[2], w[3], w[4], w[5], tostring(got)))
		elseif kind ~= nil then
			check(false, "unknown expectation line: " .. lines[i])
		end
		i = i + 1
	end

	-- write_json_str
	check(json_out.str('a"b\\c') == '"a\\"b\\\\c"', "str escapes quote and backslash")
	check(json_out.str("x\ty\n") == '"x y "', "str turns control characters into spaces")
	check(json_out.str("CREDIT \226\136\158") == '"CREDIT \226\136\158"', "str keeps UTF-8")
	check(json_out.int(42) == "42" and json_out.int(-3) == "-3", "int")
	check(json_out.bool(true) == "true" and json_out.bool(false) == "false", "bool")
	check(json_out.num(0 / 0) == "null" and json_out.num(math.huge) == "null", "num of NaN and infinity")
	require("test.tap_test").run(check)
	require("test.touch_test").run(check)
	return checks, failures
end

return M
