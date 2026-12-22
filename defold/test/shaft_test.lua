-- The owner's rule (2026-12-22, D004): in a shaft Mappy is always at its middle, in normal and in
-- bonus rounds, however he got there. Plays games with a fixed random stick and door and looks at
-- every step. Run from support_test.lua.

local BonusRoundScene = require "mappy.scenes.bonus_round_scene"
local GameSession = require "mappy.app.game_session"
local control_events = require "mappy.core.control_events"

local STEP = 0.0165
local IN_SHAFT = { shaft_fall = true, trampoline_dip = true, trampoline_rise = true, ceiling_bounce = true, fall_through = true }

local M = {}

local function bonus_plays(check)
	local steps, rebounds, worst = 0, 0, 0
	for play = 1, 30 do
		local s = BonusRoundScene.new()
		s:start_bonus(3 + 4 * (play % 4), 0, 20000, 2, 0)
		local dir, hold, before = 0, 0, nil
		for i = 1, 2700 do
			if s:phase_name() == "bonus_playing" then
				if hold <= 0 then
					dir, hold = math.random(-1, 1), math.random(3, 40)
				end
				hold = hold - 1
			elseif steps > 0 and i > 450 then
				break
			end
			s:set_player_controls({ move_x = dir })
			s:advance(STEP)
			local state = s:mappy_state_name()
			if state == "wall_rebound" and before ~= state then
				rebounds = rebounds + 1
			end
			before = state
			if s:phase_name() == "bonus_playing" and IN_SHAFT[state] then
				steps = steps + 1
				worst = math.max(worst, math.abs(s:mappy_wx() - (28 + 48 * s:shaft_idx())))
			end
		end
	end
	check(steps > 1000 and rebounds > 20, string.format("shaft: bonus plays are long enough (%d steps, %d rebounds)", steps, rebounds))
	check(worst == 0, "shaft: in the bonus round Mappy is in the middle of every shaft, off by " .. worst)
end

local function normal_plays(check, assets)
	local steps, hops, worst, worst_round = 0, 0, 0, 0
	for _, round in ipairs({ 1, 2, 5, 8, 12, 16 }) do
		local s = GameSession.new()
		local ok, err = s:init(assets or "assets", false)
		check(ok, "shaft: game data: " .. tostring(err))
		if not ok then
			return
		end
		s:set_start_round(round)
		s:reset()
		s:seek_scene("play")
		local dir, hold, before = 0, 0, nil
		for i = 1, 2400 do
			if hold <= 0 then
				dir, hold = ({ -1, -1, 1, 1, 0 })[math.random(5)], math.random(5, 70)
			end
			hold = hold - 1
			local ev = control_events.step_events()
			ev.p1_input.move_x = dir
			ev.p1_door_pressed = math.random(120) == 1
			ev.p1_input.action_door = ev.p1_door_pressed
			s:step(STEP, ev)
			if i % 50 == 0 then
				s:drain_sfx({})
				s:drain_rumble({})
			end
			local world = s:play_scene():world()
			local mappy = world:mappy()
			local state = mappy:state_name()
			if state == "hop_off_ledge" and before ~= state then
				hops = hops + 1
			end
			before = state
			local shaft = world:layout().shafts[mappy:shaft_idx() + 1]
			if IN_SHAFT[state] and shaft then
				steps = steps + 1
				local off = math.abs(mappy:wx() - shaft.actor_center_wx)
				if off > worst then
					worst, worst_round = off, round
				end
			end
		end
	end
	check(steps > 1000 and hops > 10, string.format("shaft: normal plays are long enough (%d steps, %d hops)", steps, hops))
	check(worst == 0, string.format("shaft: in round %d Mappy is %g off the middle of a shaft", worst_round, worst))
end

function M.run(check, assets)
	math.randomseed(2)
	bonus_plays(check)
	normal_plays(check, assets)
end

return M
