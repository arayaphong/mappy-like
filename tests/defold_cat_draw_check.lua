-- D062: drawing twice, pausing or skipping a picture must not advance a cat.
package.path = (arg[1] or ".") .. "/defold/?.lua;" .. package.path
local Cat = require "mappy.world.cat_actor"
local Camera = require "mappy.world.camera"
local dc = require "mappy.core.draw_commands"
local dt = require("mappy.core.constants").kSimStepSec
local cam, reused = Camera.new(), dc.reusable_draw_list()
cam:lock_unclamped(0)

local function reject_write(_, key)
	error("drawing changed " .. key)
end

local function picture(cat)
	local view = setmetatable({}, { __index = cat, __newindex = reject_write })
	local snapshot = dc.frame_draw_list()
	view:emit_draw(snapshot, cam)
	local expected = snapshot.sprites[1]
	assert(#snapshot.sprites == 1 and expected.frame_index == view:select_sprite_frame())
	dc.clear(reused)
	view:emit_draw(reused, cam, true)
	assert(reused.sprites[1].motion_held and reused.sprites[1].motion_sec == expected.motion_sec)
	dc.clear(reused)
	view:emit_draw(reused, cam)
	local actual = reused.sprites[1]
	assert(#reused.sprites == 1 and actual ~= expected)
	for k, v in pairs(expected) do assert(actual[k] == v, k) end
	for k, v in pairs(actual) do assert(expected[k] == v, k) end
	return expected
end

local ctx = { doors = {}, layout = { floors = { { uy = 208, x_min = 0, x_max = 200 } } } }
for _, kind in ipairs({ "goro", "meowky" }) do
	local cat = Cat.new()
	cat:spawn(kind, 55, 208, true)
	cat:update_scripted(2 * dt)
	assert(picture(cat).frame_index == 1)

	cat:spawn_live(kind, kind == "goro" and "patrol" or "chaser", 55.5, 208, 1)
	assert(picture(cat).walk_x == 55.5)
	cat:hit_by_door(1, true)
	for _ = 1, 14 + 180 + 2 do cat:step_live_physics(dt, ctx) end
	assert(cat:state() == "blinking")
	-- D111: the stars stop where they are when the blink starts. A bell or a wave has none.
	local bell, wave = cat:copy(), cat:copy()
	local dark = picture(cat)
	assert(dark.frame_index == 9 and not dark.motion_held)
	-- The bell retains the dark sample. A wave picks the visible body,
	-- even when the actor has never been drawn during this blink.
	assert(bell:hit_by_bell())
	wave:sweep_by_microwave(-1, 1.25 / require("mappy.core.constants").kSimStepSec)
	local stopped, swept = picture(bell), picture(wave)
	assert(stopped.frame_index == 9 and swept.frame_index == 6)
	assert(dark.daze_sec > 0 and dark.daze_still and not stopped.daze_sec and not swept.daze_sec)
	for _, cmd in ipairs({ stopped, swept }) do
		assert(cmd.motion_held and cmd.motion_sec == dark.motion_sec)
		assert(cmd.goro_act == dark.goro_act and cmd.meowky_act == dark.meowky_act)
	end
end
print("ok: D062 cat draws are read-only and frozen poses survive repeated and skipped draws")
