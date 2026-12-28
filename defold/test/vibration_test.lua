-- Exercise the same game events with phone and gamepad outputs, without driving real motors.

local constants = require "mappy.core.constants"
local control_events = require "mappy.core.control_events"
local headless_runner = require "mappy.app.headless_runner"
local rumble = require "mappy.core.rumble_events"
local vibration = require "main.vibration"

local M = {}

local function run(check, assets)
	local got = {}
	vibrate, html5 = nil, nil
	vibration.play({ rumble.DoorHitMappy }) -- no extension: nothing, and no error
	local phone = { start = function(ms) got[#got + 1] = ms end }
	vibrate = phone
	vibration.play({})
	check(#got == 0, "vibration: none without an event")
	vibration.play({ rumble.TrampolineBounce1, rumble.DoorHitMappy })
	check(#got == 1 and got[1] == 115, "vibration: one of 115 ms for the events of one step")

	local pulses = {}
	local pad = { play = function(_, spec) pulses[#pulses + 1] = spec end }
	vibration.play({ rumble.TrampolineBounce1, rumble.DoorHitMappy }, pad)
	check(#pulses == 1 and pulses[1].label == rumble.spec_for(rumble.DoorHitMappy).label,
		"gamepad: one pulse, door takes precedence")

	local scripts = {}
	local browser = { run = function(js) scripts[#scripts + 1] = js end }
	html5 = browser
	vibration.play({ rumble.TrampolineBreak })
	check(#got == 2 and #scripts == 0, "vibration: native output takes precedence")
	vibrate = nil
	vibration.play({})
	vibration.play({ rumble.TrampolineBounce2, rumble.DoorHitMappy })
	vibration.play({ rumble.TrampolineBreak })
	check(#scripts == 2 and scripts[1]:find("navigator.vibrate(115)", 1, true)
		and scripts[2] == scripts[1], "web: one 115 ms pulse per step with events")
	html5 = { run = function() error("vibration denied") end }
	vibration.play({ rumble.TrampolineBounce3 })
	html5 = browser

	local function play_outputs(session)
		local events, before, web_before = {}, #got, #scripts
		session:drain_rumble(events)
		vibrate = phone
		vibration.play(events)
		vibrate = nil
		vibration.play(events)
		vibration.play(events, pad)
		assert(#got - before == #scripts - web_before, "phone and browser pulse counts differ")
		return #got - before
	end
	local function open(scene)
		local ctx = assert(headless_runner.open_session({ assets = assets, boot_scenes = "1" }, 1))
		assert(headless_runner.start_session(ctx, scene))
		return ctx
	end

	local demo, count = open("demo-play"), 0
	for i = 0, 1500 do
		headless_runner.advance(demo, i)
		count = count + play_outputs(demo.session)
	end
	check(count == 0 and #pulses == 1, "vibration: none in the demo")

	-- Walking left from the start leads to a trampoline.
	local session = open("play").session
	local world = session:play_scene():world()
	local function walk()
		local ev = control_events.step_events()
		ev.p1_input.move_x = -1
		session:step(constants.kSimStepSec, ev)
		return play_outputs(session)
	end
	local bounced = 0
	for _ = 1, 1500 do
		bounced = walk()
		if bounced > 0 then break end
	end
	check(bounced == 1 and #pulses == 2, "vibration: a trampoline")
	world.mappy_:begin_door_knock()
	check(walk() == 1 and #pulses == 3, "vibration: a door that hits Mappy")
end

function M.run(check, assets)
	local real, browser = vibrate, html5
	run(check, assets)
	vibrate, html5 = real, browser
end

return M
