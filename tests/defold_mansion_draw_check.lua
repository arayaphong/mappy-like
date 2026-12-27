-- D066: the drawing contract is the same before and after a respawn.
package.path = (arg[1] or ".") .. "/defold/?.lua;" .. package.path
local layout = require "mappy.world.mansion_layout"
local World = require "mappy.world.mansion_world"
local dc = require "mappy.core.draw_commands"
local dt = require("mappy.core.constants").kSimStepSec

local w, out = World.new(), dc.reusable_draw_list()
local view = setmetatable({}, {
	__index = w,
	__newindex = function(_, key) error("drawing changed " .. key) end,
})
local function draw(hud, caught_sec)
	dc.clear(out)
	w:camera():lock_unclamped(0)
	view:emit_draw(out, hud, caught_sec)
	return out.bg_images
end

-- A doorway leaves the base in place. A joint replaces only the top 8 pixels.
local l = layout.mansion_layout()
l.left_wall_wx, l.right_wall_wx = 8, 200
l.overlays = { layout.decor_overlay(8, l.walls_uy, 4), layout.decor_overlay(200, l.walls_uy, 6) }
l.roof_top_image = "roof_top"
l.beams = {
	layout.beam_span(80, 16, 192, true, true, { 48, 96, 160 }, { 80, 128 }),
	layout.beam_span(112, 16, 192, true, true, {}, { 80 }),
}
l.doors = { layout.door_def(80, 88, true), layout.door_def(112, 88, true, false), layout.door_def(80, 120, true) }
w:load(l)
w:set_entry_doorway_open(true)
local bg = draw(false)
assert(bg[1].src_y == 8 and bg[1].src_h == 200 and bg[1].frame_index == 0)
assert(bg[2].src_y == 8 and bg[2].src_h == 160 and bg[2].frame_index == 1)
assert(bg[3].src_y == 192 and bg[3].src_h == 16 and bg[3].frame_index == 1)
assert(bg[4].image == l.beam_image and bg[#bg].image == l.decor_image)
assert(#out.fg_texts == 0 and #out.fg_images == 2)
assert(out.fg_images[1].image == l.roof_image and out.fg_images[2].image == l.roof_top_image)
w:set_entry_doorway_open(false)
bg = draw()
assert(bg[2].src_h == 200 and bg[3].image == l.beam_image and #out.fg_texts > 0)

-- Two hinge directions, plus an unspent door in the same column on another floor.
local function notches()
	local result = {}
	for _, cmd in ipairs(draw(false)) do
		if cmd.image == l.beam_image and (cmd.frame_index == 2 or cmd.frame_index == 4) then
			result[#result + 1] = ("%d@%.0f"):format(cmd.frame_index, cmd.rel_x * 224)
		end
	end
	return table.concat(result, " ")
end
local fresh = "2@48 2@96 2@160 4@80 4@128 4@80"
assert(notches() == fresh)
w:door_timer():set_running(true)
local first, second = w:doors()[1], w:doors()[2]
assert(first:open() and second:open())
for _ = 1, 20 do
	w:advance_timers(dt)
	first:update(dt)
	second:update(dt)
end
assert(first:power_spent() and second:power_spent() and notches() == fresh)
for _ = 1, 2 do
	w:reset_for_respawn()
	assert(notches() == "2@48 2@80 2@96 2@128 2@160 4@80")
	assert(not w:doors()[1]:is_power() and not w:doors()[2]:is_power() and w:doors()[3]:is_power())
end
l.overlays[1].trampoline_post, l.overlays[2].trampoline_post = true, true
w:load(l)
assert(notches() == fresh and w:doors()[1]:is_power())
assert(bg[1].src_h == 0 and bg[2].src_h == 0)

-- Record who draws, in order, without depending on a particular character model.
local function marker(name, hidden, surprised, goro)
	return {
		draws_behind_items = function() return hidden end,
		is_surprised = function() return surprised end,
		is_goro = function() return goro end,
		emit_draw = function(_, list, cam, hold, extra)
			local sprites = list.sprites
			sprites[#sprites + 1] = { image = name, cam = cam, hold = hold, extra = extra }
		end,
	}
end
w.cats_ = { marker("one"), marker("hiding", true, true, true), marker("surprised", false, true), marker("two") }
w.items_, w.mappy_, w.microwave_, w.gosenzo_ = marker("items"), marker("player"), marker("wave"), marker("coin")
w.trap_floors_, w.doors_, w.trampolines_, w.bells_ = { marker("trap") }, { marker("door") }, { marker("spring") }, { marker("bell") }
w.stun_signs_ = {
	{ age_steps = 0, wx = 12, uy = 80 }, { age_steps = 1, wx = -16, uy = 80 },
	{ age_steps = 1, wx = -15, uy = 80 }, { age_steps = 1, wx = 223, uy = 80, goro = true },
	{ age_steps = 1, wx = 224, uy = 80 },
}
local function order()
	local names = {}
	for i, sprite in ipairs(out.sprites) do names[i] = sprite.image end
	return table.concat(names, " ")
end
w:set_trampoline_task(true)
draw(false, 0)
local s = out.sprites
assert(order() == "trap door spring hiding items surprised player one two wave coin bell sprites/item_scores sprites/bell")
assert(s[3].hold and s[4].hold and s[6].hold and not s[7].hold and s[7].extra == 0)
assert(s[8].hold and not s[10].hold and s[11].hold and not s[12].hold)
w:set_items_shown(false)
w.mappy_caught_, w.catch_grace_steps_ = true, 0
draw(false)
assert(order() == "trap door spring hiding surprised player one two wave coin sprites/item_scores sprites/bell")
assert(not s[3].hold and s[4].hold and s[9].hold)
w:set_mappy_only_sprites(true)
w:set_frozen(true)
draw(false)
assert(order() == "trap door spring player" and s[4].hold)
local camera = {}
view:emit_cats(out, camera)
assert(order() == "trap door spring player one surprised two")
assert(s[5].cam == camera and s[5].hold == false and s[5].extra == true)
print("ok: D066 mansion walls, roof, spent doors, sprite order, holds, signs, HUD and GAME OVER")
