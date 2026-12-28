-- Run from the repository root. Rows with seed < 10 reproduce the original
-- 10 x 24 experiment. Visit <= 12 gives 20 distinct seeds per normal round.
package.path = "defold/?.lua;" .. package.path
local Session = require "mappy.app.game_session"
local idle = require("mappy.core.control_events").step_events()
local dt = require("mappy.core.constants").kSimStepSec
local function sample(session, seed, visit)
	assert(session:seek_scene("demo-play"))
	local scene = session:demo_scene()
	local world = scene:world()
	local round = world:hud().round_number
	local active, hurry, result = 0, 0, nil
	-- This diagnostic limit never ends an in-game demo or counts a stall as a loss.
	for step = 1, 20000 do
		session:step(dt, idle)
		session:drain_sfx(nil)
		if not session:demo_scene() then
			assert(session.attract_:current_scene_name() == "top5" and result)
			local items = world:items()
			print(("%d,%d,%d,%s,%.4f,%d,%d,%d,%d"):format(seed, visit, round, result,
				active * dt, #items:items() - items:remaining_count(), items:completed_pairs(), hurry, step))
			return
		end
		local phase = scene:phase_name()
		if phase == "active_play" then active = active + 1 end
		if phase == "round_clear" then result = "clear" end
		if phase == "caught_and_death" then result = "death" end
		hurry = math.max(hurry, scene:hurry_stage())
	end
	error(("stalled demo at seed %d visit %d round %d"):format(seed, visit, round))
end

print("seed,visit,round,result,active_sec,items,pairs,hurry,top5_step")
for seed = 0, 19 do
	local session = Session.new()
	assert(session:init(nil, false, seed))
	for visit = 1, seed < 10 and 24 or 12 do sample(session, seed, visit) end
end
