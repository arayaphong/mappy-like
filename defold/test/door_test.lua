-- Doors as drawn: between two pictures the leaf grows or shrinks one third of the way at every step
-- and arrives just when the game takes the next picture. The game's own progress stays in whole steps.

local constants = require "mappy.core.constants"
local control_events = require "mappy.core.control_events"
local GameSession = require "mappy.app.game_session"

local M = {}

local EPS = 1e-6

function M.run(check, assets)
	math.randomseed(2)
	local swings, between, wrong = { [true] = 0, [false] = 0 }, 0, {}
	local function rule(ok, what)
		if not ok then
			wrong[what] = (wrong[what] or 0) + 1
		end
	end
	for _, round in ipairs({ 1, 2, 4, 5, 6, 8 }) do
		local s = GameSession.new()
		local ok, err = s:init(assets or "assets", false)
		check(ok, "doors: game data: " .. tostring(err))
		if not ok then
			return
		end
		s:set_start_round(round)
		s:reset()
		s:seek_scene("play")
		local dir, hold, last, last_doors = 0, 0, {}, nil
		for i = 1, 2400 do
			if hold <= 0 then
				dir, hold = ({ -1, -1, 1, 1, 0 })[math.random(5)], math.random(5, 70)
			end
			hold = hold - 1
			local ev = control_events.step_events()
			ev.p1_input.move_x = dir
			ev.p1_door_pressed = math.random(20) == 1
			ev.p1_input.action_door = ev.p1_door_pressed
			s:step(constants.kSimStepSec, ev)
			if i % 50 == 0 then
				s:drain_sfx({})
				s:drain_rumble({})
			end
			local world = s:play_scene():world()
			if world.doors_ ~= last_doors then
				last, last_doors = {}, world.doors_
			end
			for k, door in ipairs(world.doors_) do
				local p, u, closing = door.progress_, door:drawn_swing(), door:is_closing()
				local was = last[k]
				rule(p == math.floor(p), "the game's progress is whole")
				if not closing and not door:is_opening() then
					rule(u == p, "a door at rest is drawn whole")
				else
					local ahead = closing and p - u or u - p
					rule(ahead > -EPS and ahead < 0.7, "drawn before its time")
					if ahead > EPS then
						between = between + 1
					end
				end
				if was and (was.closing or was.opening) and p ~= was.p then
					swings[was.closing] = swings[was.closing] + 1
					local gap = math.abs(p - was.u)
					-- The first picture may come at once, on the step of the button or the one after.
					if was.steps >= 3 then
						rule(gap < 0.34, "the leaf arrives as the next picture comes")
					end
				end
				if was and was.p == p and was.closing == closing and was.opening == door:is_opening() then
					local d = closing and was.u - u or u - was.u
					rule(d > -EPS, "the leaf never goes back")
				end
				local same = was and was.closing == closing and was.opening == door:is_opening()
				last[k] = { p = p, u = u, closing = closing, opening = door:is_opening(), steps = same and was.steps + 1 or 1 }
			end
		end
	end
	check(swings[true] > 60 and swings[false] > 60 and between > 200,
		string.format("doors: enough swings (%d opening, %d closing, %d between pictures)", swings[false], swings[true], between))
	local all = ""
	for what, n in pairs(wrong) do
		all = all .. " / " .. what .. ": " .. n
	end
	check(all == "", "doors: broken rules" .. all)
end

return M
