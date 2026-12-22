-- Fast development runner: the same headless run as defold/main/headless.script, in a plain
-- LuaJIT instead of dmengine_headless (no build step). tools/defold/mappy-headless uses it when
-- MAPPY_DEFOLD_LUAJIT=1. The engine run stays the reference: check results there before a commit.
--     luajit tools/defold/luajit_main.lua ROOT ARGS_FILE

local root, args_path = arg[1], arg[2]
package.path = root .. "/defold/?.lua;" .. package.path

local args = {}
for line in assert(io.open(args_path, "r")):lines() do
	local key, value = line:match("^([^\t]+)\t(.*)$")
	if key then
		args[key] = value
	end
end

local function fail(message)
	io.stderr:write("mappy-defold: " .. message .. "\n")
	os.exit(2)
end

if args.unit_tests then
	local support_test = require "test.support_test"
	local checks, failures = support_test.run(args.unit_tests, args.assets)
	local out = assert(io.open(args.unit_out, "w"))
	out:write(string.format("checks %d failures %d\n", checks, #failures))
	for _, line in ipairs(failures) do
		out:write(line, "\n")
	end
	out:close()
	os.exit(0)
end

local headless_runner = require "mappy.app.headless_runner"
local ok, status, message = xpcall(function()
	return headless_runner.run(args)
end, debug.traceback)
if not ok then
	fail("Lua error: " .. tostring(status))
end
if status ~= 0 then
	fail(message or "failed")
end
os.exit(0)
