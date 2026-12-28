-- Run from the repository root with luajit -joff. Time only the route
-- preparation and goal selection calls. Do not add clocks to the game.
package.path = "defold/?.lua;" .. package.path
local Session = require "mappy.app.game_session"
local Goal = require "mappy.scenes.demo_goal"
local Routes = require "mappy.scenes.demo_routes"
local idle = require("mappy.core.control_events").step_events()
local dt = require("mappy.core.constants").kSimStepSec
local seed = tonumber(arg[1]) or 2
local session = Session.new()
assert(session:init(nil, false, seed))
local visit, round, tick
local function measure(module, key)
	local original = module[key]
	module[key] = function(self, ...)
		-- Keep temporary tables alive until the second heap reading.
		-- This is Lua heap growth, not native memory or retained bytes.
		collectgarbage("stop")
		local kb = collectgarbage("count")
		local start = os.clock()
		local result = original(self, ...)
		local elapsed = os.clock() - start
		local growth = collectgarbage("count") - kb
		collectgarbage("restart")
		print(("%d,%d,%d,%d,%s,%.3f,%.3f"):format(seed, visit, round, tick, key, elapsed * 1000, growth))
		return result
	end
end

measure(Goal, "plan")
measure(Routes, "prepare")
print("seed,visit,round,step,operation,cpu_ms,lua_kib")
for i = 1, 12 do
	assert(session:seek_scene("demo-play"))
	visit, round = i, session:demo_scene():world():hud().round_number
	for step = 1, 20000 do
		tick = step
		session:step(dt, idle)
		session:drain_sfx(nil)
		if not session:demo_scene() then break end
	end
	assert(session.attract_:current_scene_name() == "top5", "demo did not end on round " .. round)
end
