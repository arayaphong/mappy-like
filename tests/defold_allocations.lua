-- luajit -joff tests/defold_allocations.lua [source directory]
-- Window update including mesh construction. Engine calls are stubs. Stop GC only
-- during each short sample to measure allocation, not live memory or frame time.
package.path = (arg[1] or "defold") .. "/?.lua;defold/?.lua;" .. package.path
local function noop() end
local function identity(x) return x end
hash = identity
msg = { post = noop, url = identity }
go = { get = identity, set = noop }
vmath = { vector4 = noop }
buffer = { VALUE_TYPE_FLOAT32 = 1, create = function() return {} end, get_stream = function() return {} end }
resource = { set_buffer = noop }
sound = { play = noop, stop = noop, pause = noop }
window = { set_listener = noop }
sys = { get_sys_info = function() return { system_name = "Android" } end, get_config_int = function() return 1 end }

local game = require "main.game_loop"
local hz = 120
for _, round in ipairs({ 1, 3, 8 }) do
	local state = {}
	game.setup(state)
	game.start(state, "assets")
	math.randomseed(2)
	state.session:set_start_round(round)
	assert(state.session:seek_scene(round == 3 and "bonus" or "play"))
	local function second()
		for _ = 1, hz do game.update(state, 1 / hz) end
	end
	second()
	second()
	local allocated = 0
	for _ = 1, 12 do
		collectgarbage("collect")
		collectgarbage("stop")
		local before = collectgarbage("count")
		second()
		allocated = allocated + collectgarbage("count") - before
		collectgarbage("restart")
	end
	print(string.format("round %d: %.2f KiB/update at %d Hz", round, allocated / (12 * hz), hz))
end
