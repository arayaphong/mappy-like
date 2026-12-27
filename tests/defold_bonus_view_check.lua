-- D064: drawing the same bonus step twice must leave both the course and the score alone.
package.path = (arg[1] or ".") .. "/defold/?.lua;" .. package.path
local Bonus = require "mappy.scenes.bonus_round_scene"
local dc = require "mappy.core.draw_commands"
local fixtures = require "test.fixtures"
local constants = require "mappy.core.constants"
local dt = constants.kSimStepSec
local scene, out = Bonus.new(), dc.reusable_draw_list()
scene:start_bonus(11, 9990, 20000, 2, 0)

local function reject_write(_, key)
	error("drawing changed " .. key)
end
local hud = setmetatable({}, { __index = scene.hud_, __newindex = reject_write })
local view = setmetatable({ hud_ = hud }, { __index = scene, __newindex = reject_write })

local function same(a, b)
	for key, value in pairs(a) do
		if type(value) == "table" then
			same(value, b[key])
		else
			assert(value == b[key], key)
		end
	end
	for key in pairs(b) do assert(a[key] ~= nil, key) end
end

local function picture(steps)
	scene:advance(steps * dt)
	local snapshot = dc.frame_draw_list()
	view:collect_draw_commands(snapshot)
	view:collect_draw_commands(out)
	same(snapshot, out)
end

local function shows(text, row)
	for _, cmd in ipairs(out.fg_texts) do
		if cmd.text == text and (not row or cmd.rel_y == row / constants.kGridRows) then return true end
	end
	return false
end

local function badges(image)
	local count = 0
	for _, cmd in ipairs(out.hud_images) do
		if cmd.image == image then count = count + 1 end
	end
	return count
end

picture(96)
assert(shows("BONUS ROUND") and shows("ENDS") and #out.sprites == 2)
picture(254 - 96)
assert(not shows("BONUS ROUND") and #out.sprites == 2)
picture(1)
assert(#out.sprites == 0 and #out.bg_images == 0)
picture(1)
assert(#out.bg_images == 1 and #out.bg_trampolines > 0 and #out.sprites == 0)
picture(95)
assert(out.sprites[1].image == "sprites/balloon_red")
picture(1)
assert(out.sprites[1].image == "sprites/mappy" and out.sprites[1].motion_held)
picture(157 - 96)
assert(scene:phase_name() == "bonus_playing" and not out.sprites[1].motion_held)

-- One landing earns 10 points. The tally now starts on a 1UP blink boundary.
for i = 1, 13 do
	if i <= 6 then scene:note_buttons(i <= 3, i > 3) end
	scene:advance(dt)
end
assert(scene:score_1up() == 10000)
fixtures.pop_red_balloons(scene, 15, false)
fixtures.pop_goro_balloon(scene)
picture(24)
assert(out.sprites[1].mappy_act == 1 and out.sprites[2].goro_act == 3)
picture(151 - 24)
assert(scene:phase_name() == "bonus_end_pause" and #out.bg_images > 0 and shows("HIGH SCORE"))
picture(1)
assert(scene:phase_name() == "bonus_tally" and scene:tally_step() == 0)
assert(#out.bg_images == 0 and #out.bg_trampolines == 0 and #out.sprites == 2)
assert(out.sprites[1].motion_held and out.sprites[2].motion_held and shows("HIGH SCORE"))
local function tally_at(step)
	picture(step - scene:tally_step())
	assert(scene:tally_step() == step)
end

tally_at(1)
assert(#out.sprites == 0 and shows("1UP   HIGH SCORE") and not shows("EARNINGS"))
tally_at(2)
assert(shows("EARNINGS"))
tally_at(443)
assert(shows("TOTAL") and not shows("10000", 27))
tally_at(444)
assert(shows("10000", 27) and shows("10000", 1))
tally_at(485)
assert(not shows("ALL RIGHTS RESERVED") and badges("ui/life_badge") == 2)
tally_at(486)
assert(shows("ALL RIGHTS RESERVED") and out.fg_texts[2].text == "20000")
assert(scene:score_1up() == 20000 and badges("ui/life_badge") == 3)
tally_at(576)
assert(badges("ui/round_rose") == 1)
tally_at(577)
assert(badges("ui/round_rose") == 2 and scene:round_number() == 11 and scene.hud_.round_number == 11)
tally_at(578)
assert(not shows("EARNINGS") and #out.sprites == 2)
tally_at(579)
assert(#out.sprites == 0 and scene:score_1up() == 20000 and scene:reserve_lives() == 3)
print("ok: D064 repeated bonus draws preserve the opening, tally, 1UP, extra life and next round preview")
