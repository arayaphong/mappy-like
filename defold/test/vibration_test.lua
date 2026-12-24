-- Exercise the same game events with phone and gamepad outputs, without driving real motors.

local constants = require "mappy.core.constants"
local control_events = require "mappy.core.control_events"
local headless_runner = require "mappy.app.headless_runner"
local rumble = require "mappy.core.rumble_events"
local vibration = require "main.vibration"

local M = {}

local function run(check, assets)
	local got = {}
	vibrate = nil
	vibration.play({ rumble.DoorHitMappy }) -- no extension: nothing, and no error
	vibrate = { start = function(ms) got[#got + 1] = ms end }
	vibration.play({})
	check(#got == 0, "vibration: none without an event")
	vibration.play({ rumble.TrampolineBounce1, rumble.DoorHitMappy })
	check(#got == 1 and got[1] == 115, "vibration: one of 115 ms for the events of one step")

	local pulses = {}
	local pad = { play = function(_, spec) pulses[#pulses + 1] = spec end }
	vibration.play({ rumble.TrampolineBounce1, rumble.DoorHitMappy }, pad)
	check(#pulses == 1 and pulses[1].label == rumble.spec_for(rumble.DoorHitMappy).label,
		"gamepad: one pulse, door takes precedence")

	local function step(ctx, i)
		headless_runner.advance(ctx, i)
		local events = {}
		ctx.session:drain_rumble(events)
		local before = #got
		vibration.play(events)
		vibration.play(events, pad)
		return #got - before
	end
	local function open(scene)
		local ctx = assert(headless_runner.open_session({ assets = assets, boot_scenes = "1" }, 1))
		assert(headless_runner.start_session(ctx, scene))
		return ctx
	end

	local demo, count = open("demo-play"), 0
	for i = 0, 1500 do count = count + step(demo, i) end
	check(count == 0 and #pulses == 1, "vibration: none in the demo")

	-- Walking left from the start leads to a trampoline.
	local session = open("play").session
	local world = session:play_scene():world()
	local function walk()
		local ev = control_events.step_events()
		ev.p1_input.move_x = -1
		session:step(constants.kSimStepSec, ev)
		local events, before = {}, #got
		session:drain_rumble(events)
		vibration.play(events)
		vibration.play(events, pad)
		return #got - before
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
	local real = vibrate
	run(check, assets)
	vibrate = real
end

return M
