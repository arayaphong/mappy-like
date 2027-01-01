-- Append the mansion's layers to a scene draw list. A scene can supply
-- its own HUD, a capture clock, or a different camera for GAME OVER.
local dc = require "mappy.core.draw_commands"
local hud = require "mappy.core.hud"
local burst = require "mappy.world.burst"
local adrenaline = require "mappy.world.adrenaline"
local clover = require "mappy.world.clover"
local Camera = require "mappy.world.camera"
local kRefW = require("mappy.core.constants").kRefW
local M = {}

function M.emit_cats(self, out, view)
	for _, cat in ipairs(self.cats_) do
		if not cat:is_goro() then
			cat:emit_draw(out, view, false, true)
		end
	end
end

local function emit_stun_signs(out, cam, signs)
	for _, sign in ipairs(signs) do
		if sign.age_steps >= 1 then
			local sx = cam:sprite_to_screen_x(sign.wx)
			if sx + 16 > 0 and sx < kRefW then
				local cmd = dc.image_cmd(out)
				cmd.image = sign.goro and "sprites/bell" or "sprites/item_scores"
				cmd.frame_index = 2
				cmd.frame_w = 16
				cmd.rel_x = sx / kRefW
				cmd.rel_y = Camera.to_rel_y(sign.uy)
				out.sprites[#out.sprites + 1] = cmd
			end
		end
	end
end

local function emit_sprites(self, out, cam, settled, caught_sec)
	local held = self.frozen_ or self.mappy_holds_one_step_
	if self.mappy_only_sprites_ then
		self.mappy_:emit_draw(out, cam, held, caught_sec)
		return
	end

	-- Keep spawn order within each group. A hiding cat goes behind the
	-- goods even when surprised. A revealed, surprised cat goes behind Mappy.
	local cats_held = self.frozen_ or settled or caught_sec ~= nil
	adrenaline.emit_draw(self, out, cam, held)
	for _, cat in ipairs(self.cats_) do
		if cat:draws_behind_items() then
			cat:emit_draw(out, cam, cats_held)
		end
	end
	if self.items_shown_ then self.items_:emit_draw(out, cam) end
	burst.emit_draw(self, out, cam, cats_held)
	for _, cat in ipairs(self.cats_) do
		if not cat:draws_behind_items() and cat:is_surprised() then
			cat:emit_draw(out, cam, cats_held)
		end
	end
	self.mappy_:emit_draw(out, cam, held, caught_sec)
	for _, cat in ipairs(self.cats_) do
		if not cat:draws_behind_items() and not cat:is_surprised() then
			cat:emit_draw(out, cam, cats_held)
		end
	end
	self.microwave_:emit_draw(out, cam, settled)
	self.gosenzo_:emit_draw(out, cam, cats_held)
	if self.items_shown_ then
		for _, bell in ipairs(self.bells_) do
			bell:emit_draw(out, cam, settled)
		end
	end
	emit_stun_signs(out, cam, self.stun_signs_)
	clover.emit_draw(self, out, cam, cats_held)
end

function M.emit_draw(self, out, include_hud, caught_sec)
	local cam = burst.shaken(self, self.camera_)
	local settled = self:is_catch_settled()
	self.structure_:emit_draw(out, cam, self.entry_doorway_open_)
	for _, trap in ipairs(self.trap_floors_) do
		trap:emit_draw(out, cam)
	end
	for _, door in ipairs(self.doors_) do
		door:emit_draw(out, cam)
	end
	local running = self.trampoline_task_on_ and not settled
	for _, trampoline in ipairs(self.trampolines_) do
		trampoline:emit_draw(out, cam, running)
	end
	emit_sprites(self, out, cam, settled, caught_sec)
	if include_hud ~= false then hud.emit_hud(out, self.hud_) end
end

return M
