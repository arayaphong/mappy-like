-- Take one complete colour cycle from the two game emitters at zero phase.
package.path = "defold/?.lua;" .. package.path
local Items = require "mappy.world.item_system"
local Beam = require "mappy.world.microwave"
local Camera = require "mappy.world.camera"
local draw = require "mappy.core.draw_commands"
local step = require("mappy.core.constants").kSimStepSec
local list, cam = draw.reusable_draw_list(), Camera.new()
local items = Items.new()
items:load({{item_type = 0, score_wx = 64, score_uy = 64}})
local item = items:items()[1]
item.collected, item.mult_badge = true, 0

local function score(n, goro)
	local beam = Beam.new()
	beam:fire(80, 100, -1)
	beam.active_ = false
	local points = beam:start_score_popup(n, goro, 0)
	return beam, points
end

local function colour(name)
	for _, cmd in ipairs(list.sprites) do
		if cmd.image == name then return cmd.frame_index % 3 end
	end
	error("No visible " .. name)
end

local wave = score(4, true)
local badges, waves = {}, {}
for i = 1, 12 do
	draw.clear(list)
	items:step_badge_colour(step, cam)
	items:emit_draw(list, cam)
	wave:emit_draw(list, cam)
	badges[i] = colour("sprites/multipliers")
	waves[i] = colour("sprites/wave_scores")
	wave:update(step, cam:scroll_px())
end

local points = {}
for n = 1, 9 do
	local _, base = score(n, false)
	local _, doubled = score(n, true)
	assert(doubled == base * 2)
	points[n] = base
end
print(string.format('{"step":%g,"badges":[%s],"waves":[%s],"points":[%s]}',
	step * 1000, table.concat(badges, ","), table.concat(waves, ","), table.concat(points, ",")))
