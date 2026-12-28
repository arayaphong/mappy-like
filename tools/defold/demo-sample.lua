-- Run from the repository root. Rows with seed < 10 reproduce the original
-- 10 x 24 experiment. Visit <= 12 gives 20 distinct seeds per normal round.
package.path = "defold/?.lua;" .. package.path
local Session = require "mappy.app.game_session"
local idle = require("mappy.core.control_events").step_events()
local dt = require("mappy.core.constants").kSimStepSec
local difficulty = require "mappy.world.round_difficulty"

-- Count repeated landings on the same side of a floor since the last
-- pickup. A legitimate detour can also do this. It isn't a deadlock.
local function observe(progress, world, player)
	local remaining = world:items():remaining_count()
	if progress.remaining ~= remaining then
		progress.remaining, progress.landings = remaining, {}
	end
	local on_floor = player:is_on_floor()
	if on_floor and progress.airborne then
		local floor = player:find_floor_segment_at(world:layout(), player:wx(), player:uy())
		local key = 2 * floor + (player:facing_right() and 1 or 0)
		if progress.landings[key] then progress.returns = progress.returns + 1 end
		progress.landings[key] = true
	end
	progress.airborne = not on_floor
	local x = on_floor and player:wx() or nil
	progress.still = x and x == progress.x and progress.still + 1 or 0
	progress.x = x
	if progress.still == math.ceil(1 / dt) then progress.stops = progress.stops + 1 end
end

local function sample(session, seed, visit)
	assert(session:seek_scene("demo-play"))
	local scene = session:demo_scene()
	local world = scene:world()
	local round = world:hud().round_number
	assert(not difficulty.is_bonus_round(round))
	local progress = { returns = 0, stops = 0, still = 0 }
	local wave_hits, connected = 0, false
	-- Count confirmed door bonuses, not every knockback pose (which can
	-- also come from touching a thrown player). Observe this demo only.
	local knocks, waves, swept, self_hits = 0, 0, 0, 0
	local award = world.add_door_knock_bonus
	function world:add_door_knock_bonus(count)
		knocks = knocks + count
		award(self, count)
	end
	local drops, bell_hits, opened, trapped, falls = 0, 0, 0, 0, 0
	local previous = {}
	local function entered(actor, state)
		local changed = previous[actor] ~= state
		previous[actor] = state
		return changed
	end
	local carried, hit, active_wave = {}, false, false
	local active, hurry, result = 0, 0, nil
	-- This diagnostic limit never ends an in-game demo or counts a stall as a loss.
	for step = 1, 20000 do
		session:step(dt, idle)
		session:drain_sfx(nil)
		if not session:demo_scene() then
			assert(session.attract_:current_scene_name() == "top5" and result)
			assert(world:hud().round_number == round)
			local items = world:items()
			print(("%d,%d,%d,%s,%.4f,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d"):format(seed, visit, round, result,
				active * dt, #items:items() - items:remaining_count(), items:completed_pairs(), hurry, step,
				knocks, waves, swept, self_hits, drops, bell_hits, opened, trapped, falls,
				wave_hits, progress.returns, progress.stops))
			return
		end
		for _, bell in ipairs(world:bells()) do
			if entered(bell, bell:state()) and bell:state() == "falling" then drops = drops + 1 end
		end
		for _, trap in ipairs(world:trap_floors()) do
			if entered(trap, trap:state()) and trap:state() == "open" then opened = opened + 1 end
		end
		local player = world:mappy()
		if entered(player, player:state()) and player:state() == "trap_fall" then falls = falls + 1 end
		local now = player:state() == "door_knockback"
		if now and not hit then self_hits = self_hits + 1 end
		hit = now
		local beam = world:microwave():is_active()
		if beam and not active_wave then waves, connected = waves + 1, false end
		active_wave = beam
		for _, cat in ipairs(world:cats()) do
			if entered(cat, cat:state()) then
				if cat:state() == "bell_stunned" then bell_hits = bell_hits + 1 end
				if cat:state() == "trap_fall" then trapped = trapped + 1 end
			end
			local on_wave = cat:is_wave_carried()
			if on_wave and not carried[cat] then
				swept = swept + 1
				if not connected then wave_hits, connected = wave_hits + 1, true end
			end
			carried[cat] = on_wave
		end
		local phase = scene:phase_name()
		if phase == "active_play" then
			active = active + 1
			observe(progress, world, player)
		end
		if phase == "round_clear" then result = "clear" end
		if phase == "caught_and_death" then result = "death" end
		hurry = math.max(hurry, scene:hurry_stage())
	end
	error(("stalled demo at seed %d visit %d round %d"):format(seed, visit, round))
end

print("seed,visit,round,result,active_sec,items,pairs,hurry,top5_step,door_bonus_hits,waves,swept,self_hits,bell_drops,bell_hits,traps_opened,cats_dropped,player_dropped,waves_hit,repeat_landings,stops_1s")
local first = tonumber(arg[1]) or 0
for seed = first, first + 19 do
	local session = Session.new()
	assert(session:init(nil, false, seed))
	for visit = 1, seed < 10 and 24 or 12 do sample(session, seed, visit) end
end
