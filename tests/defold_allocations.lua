-- luajit -joff tests/defold_allocations.lua [--check] [source directory]
-- Window update including mesh construction. Engine calls are stubs. Stop GC only
-- during each short sample to measure allocation, not live memory or frame time.
local check = arg[1] == "--check"
local source = arg[check and 2 or 1] or "defold"
assert(not jit.status(), "run with luajit -joff")
assert(not arg[check and 3 or 2],
	"usage: luajit -joff tests/defold_allocations.lua [--check] [source directory]")
assert(io.open(source .. "/main/game_loop.lua")):close()
package.path = source .. "/?.lua;defold/?.lua;" .. package.path
local function noop() end
local function identity(x) return x end
hash = identity
msg = { post = noop, url = identity }
factory = { create = identity }
model = { play_anim = noop }
go = { get = identity, set = noop, set_position = noop }
vmath = { vector3 = noop, vector4 = noop }
buffer = { VALUE_TYPE_FLOAT32 = 1, create = function() return {} end, get_stream = function() return {} end }
resource = { set_buffer = noop }
sound = { play = noop, stop = noop, pause = noop }
window = { set_listener = noop }
sys = { get_sys_info = function() return { system_name = "Android" } end, get_config_int = function() return 1 end }

local game = require "main.game_loop"
local touch = require "main.touch"
local hz, seed, warmup, duration = 120, 2, 2, 12
local runs = check and 3 or 1
print(string.format("%s %s/%s -joff, seed %d, %d Hz, warmup %ds, sample %ds, %d run(s)",
	jit.version, jit.os, jit.arch, seed, hz, warmup, duration, runs))

local function measure(second)
	for _ = 1, warmup do second() end
	local allocated = 0
	for _ = 1, duration do
		collectgarbage("collect")
		collectgarbage("stop")
		local before = collectgarbage("count")
		second()
		allocated = allocated + (collectgarbage("count") - before)
		collectgarbage("restart")
	end
	return allocated * 1024 / (duration * hz)
end

local function scene(round)
	local state = {}
	game.setup(state)
	game.start(state, "assets")
	math.randomseed(seed)
	state.session:set_start_round(round)
	assert(state.session:seek_scene(round == 3 and "bonus" or "play"))
	return measure(function()
		for _ = 1, hz do game.update(state, 1 / hz) end
	end)
end

-- One pair covers the GUI and render script. Exclude engine-side table creation.
local safe = { inset_left = 0, inset_top = 0, inset_right = 0, inset_bottom = 0 }
window.get_safe_area = function() return safe end
local function layout()
	touch.on = true
	return measure(function()
		for _ = 1, hz do
			touch.layout(412, 915)
			touch.picture_rect(412, 915)
		end
	end)
end

-- Fixed budgets from D017, in bytes. See tools/defold/profile/README.md.
local failed = false
local function report(name, unit, limit, sample, round)
	local values = {}
	for i = 1, runs do values[i] = sample(round) end
	table.sort(values)
	local median = values[(runs + 1) / 2]
	print(string.format("%s: %.2f KiB/%s, median %.3f B/%s (min %.3f, max %.3f)",
		name, median / 1024, unit, median, unit, values[1], values[runs]))
	if check and median > limit then
		failed = true
		io.stderr:write(string.format("FAIL %s: %.3f B/%s exceeds limit %d by %.3f B/%s\n",
			name, median, unit, limit, median - limit, unit))
	end
end

report("R1", "update", 2464, scene, 1)
report("B3", "update", 2512, scene, 3)
report("R8", "update", 3168, scene, 8)
report("layout", "pair", 16, layout)
if failed then os.exit(1) end
if check then print("ok: all four allocation budgets passed") end
