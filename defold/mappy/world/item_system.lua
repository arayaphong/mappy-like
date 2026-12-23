-- Port of reimpl/src/world/item_system.hpp / item_system.cpp: the stolen goods, the blinking
-- partner of a started pair, score signs, pair badges and their sounds.

local constants = require "mappy.core.constants"
local draw_commands = require "mappy.core.draw_commands"
local hud_mod = require "mappy.core.hud"
local numeric = require "mappy.support.numeric"

local kRefW, kSimStepSec, kTimeEpsilon = constants.kRefW, constants.kSimStepSec, constants.kTimeEpsilon
local trunc, idiv, imod, lround = numeric.trunc, numeric.idiv, numeric.imod, numeric.lround
local floor, abs, min = math.floor, math.abs, math.min

local kScorePopupSec = 121.0 * kSimStepSec
local kMultiplierBadgeSec = 120.0 * kSimStepSec
local kBlinkToggleSec = 4.0 * kSimStepSec
local kMaxMultiplier = 6

-- One clock for the whole program (a C++ static member).
local badge_colour_sec = 0.0

local ItemSystem = {}
ItemSystem.__index = ItemSystem

local function copy_def(d)
	return {
		item_type = d.item_type, pair_id = d.pair_id, wx = d.wx, uy = d.uy, score_wx = d.score_wx,
		score_uy = d.score_uy, pickup_left_ext = d.pickup_left_ext, pickup_right_ext = d.pickup_right_ext,
	}
end

local function copy_instance(i)
	return {
		def = copy_def(i.def), collected = i.collected, blink_sec = i.blink_sec, popup_sec = i.popup_sec,
		multiplier = i.multiplier, mult_badge = i.mult_badge, hold_hidden = i.hold_hidden,
	}
end

function ItemSystem.new()
	return setmetatable({ items_ = {}, visible_ = true, active_blink_pair_ = -1, completed_pairs_ = 0 }, ItemSystem)
end

function ItemSystem:copy()
	local items = {}
	for i, inst in ipairs(self.items_) do
		items[i] = copy_instance(inst)
	end
	return setmetatable({
		items_ = items, visible_ = self.visible_, active_blink_pair_ = self.active_blink_pair_,
		completed_pairs_ = self.completed_pairs_,
	}, ItemSystem)
end

function ItemSystem:load(defs)
	self.items_ = {}
	for i, def in ipairs(defs) do
		self.items_[i] = {
			def = copy_def(def), collected = false, blink_sec = 0.0, popup_sec = 0.0,
			multiplier = 1, mult_badge = -1, hold_hidden = false,
		}
	end
	self.visible_ = true
	self.active_blink_pair_ = -1
	self.completed_pairs_ = 0
end

function ItemSystem.blink_hidden(inst)
	return inst.blink_sec > -kTimeEpsilon
		and bit.band(trunc(floor(inst.blink_sec / kBlinkToggleSec + 1e-6)), 1) ~= 0
end
local blink_hidden = ItemSystem.blink_hidden

function ItemSystem:set_visible(v) self.visible_ = v end
function ItemSystem:is_visible() return self.visible_ end
function ItemSystem:items() return self.items_ end
function ItemSystem:completed_pairs() return self.completed_pairs_ end
function ItemSystem:active_blink_pair() return self.active_blink_pair_ end

function ItemSystem:all_collected()
	if #self.items_ == 0 then
		return false
	end
	for _, inst in ipairs(self.items_) do
		if not inst.collected then
			return false
		end
	end
	return true
end

function ItemSystem:remaining_count()
	local count = 0
	for _, inst in ipairs(self.items_) do
		if not inst.collected then
			count = count + 1
		end
	end
	return count
end

function ItemSystem:any_badge_showing()
	for _, inst in ipairs(self.items_) do
		if inst.collected and inst.mult_badge >= 0 and inst.popup_sec + kTimeEpsilon < 120.0 * kSimStepSec then
			return true
		end
	end
	return false
end

function ItemSystem:count_uncollected_in_pair(pair_id)
	local count = 0
	for _, inst in ipairs(self.items_) do
		if not inst.collected and inst.def.pair_id == pair_id then
			count = count + 1
		end
	end
	return count
end

function ItemSystem:clear_popups_for_respawn()
	for _, inst in ipairs(self.items_) do
		if inst.collected then
			inst.popup_sec = 999.0
		end
		inst.blink_sec = 0.0
		inst.hold_hidden = false
	end
	self.active_blink_pair_ = -1
	self.completed_pairs_ = 0
end

function ItemSystem:step(dt_sec, mappy_wx, mappy_uy, mappy_can_pickup, hud, sfx_out)
	if dt_sec <= 0.0 then
		return
	end
	local items = self.items_
	for _, inst in ipairs(items) do
		inst.hold_hidden = false
		if not inst.collected then
			if self.visible_ and self.active_blink_pair_ == inst.def.pair_id then
				inst.blink_sec = inst.blink_sec + dt_sec
			end
		else
			inst.popup_sec = inst.popup_sec + dt_sec
		end
	end
	if not self.visible_ or not mappy_can_pickup then
		return
	end
	for taken, inst in ipairs(items) do
		if not inst.collected then
			local same_floor = abs(mappy_uy - inst.def.uy) < 4.0
			local whole_wx = floor(mappy_wx + 1e-6)
			local in_x = (whole_wx + 1e-6 >= inst.def.wx - inst.def.pickup_left_ext)
				and (whole_wx - 1e-6 <= inst.def.wx + inst.def.pickup_right_ext)
			if same_floor and in_x then
				inst.collected = true
				inst.popup_sec = 0.0
				if self.active_blink_pair_ == inst.def.pair_id then
					local badge_showing = false
					for _, other in ipairs(items) do
						if other.collected and other.mult_badge >= 0 and other.popup_sec + kTimeEpsilon < kMultiplierBadgeSec then
							badge_showing = true
						end
					end
					self.completed_pairs_ = self.completed_pairs_ + 1
					inst.multiplier = min(self.completed_pairs_ + 1, kMaxMultiplier)
					inst.mult_badge = badge_showing and -1 or inst.multiplier - 2
					self.active_blink_pair_ = -1
				else
					for _, other in ipairs(items) do
						if not other.collected and self.active_blink_pair_ >= 0
							and other.def.pair_id == self.active_blink_pair_ and blink_hidden(other) then
							other.hold_hidden = true
						end
					end
					if self:count_uncollected_in_pair(inst.def.pair_id) > 0 then
						self.active_blink_pair_ = inst.def.pair_id
						for j, other in ipairs(items) do
							if not other.collected and other.def.pair_id == inst.def.pair_id then
								other.blink_sec = (j > taken) and 0.0 or -kSimStepSec
							end
						end
					else
						self.active_blink_pair_ = -1
					end
				end
				local base_pts = (inst.def.item_type + 1) * 100
				if hud_mod.add_score(hud, base_pts * inst.multiplier) then
					sfx_out[#sfx_out + 1] = "sfx_extra_life"
				end
				sfx_out[#sfx_out + 1] = "sfx_item"
			end
		end
	end
end

function ItemSystem:badge_on_screen(inst, cam)
	if not self.visible_ or not inst.collected or inst.mult_badge < 0
		or inst.popup_sec + kTimeEpsilon >= kMultiplierBadgeSec then
		return false
	end
	local mx = lround(cam:sprite_to_screen_x(inst.def.score_wx + 16.0))
	return mx + 16.0 > 0.0 and mx < kRefW
end

function ItemSystem:step_badge_colour(dt_sec, cam)
	for _, inst in ipairs(self.items_) do
		if self:badge_on_screen(inst, cam) then
			badge_colour_sec = badge_colour_sec + dt_sec
			return
		end
	end
end

function ItemSystem:emit_draw(out, cam)
	if not self.visible_ then
		return
	end
	local sprites = out.sprites
	for _, inst in ipairs(self.items_) do
		local def = inst.def
		if not inst.collected then
			if not (inst.hold_hidden or (self.active_blink_pair_ == def.pair_id and blink_hidden(inst))) then
				local sx = cam:sprite_to_screen_x(def.wx)
				if sx + 16.0 > 0.0 and sx < kRefW then
					local cmd = draw_commands.image_cmd(out)
					cmd.image = "sprites/items"
					cmd.frame_index = def.item_type
					cmd.frame_w = 16
					cmd.rel_x = sx / kRefW
					cmd.rel_y = cam.to_rel_y(def.uy)
					sprites[#sprites + 1] = cmd
				end
			end
		elseif inst.popup_sec + kTimeEpsilon < kScorePopupSec then
			local sx = cam:sprite_to_screen_x(def.score_wx)
			if sx + 16.0 > 0.0 and sx < kRefW then
				local cmd = draw_commands.image_cmd(out)
				cmd.image = "sprites/item_scores"
				cmd.frame_index = def.item_type
				cmd.frame_w = 16
				cmd.rel_x = sx / kRefW
				cmd.rel_y = cam.to_rel_y(def.score_uy)
				sprites[#sprites + 1] = cmd
			end
			if inst.mult_badge >= 0 and inst.popup_sec + kTimeEpsilon < kMultiplierBadgeSec then
				local mx = cam:sprite_to_screen_x(def.score_wx + 16.0)
				if mx + 16.0 > 0.0 and mx < kRefW then
					local ticks = trunc(floor(badge_colour_sec / kSimStepSec + 1e-6))
					local pal = idiv(imod(imod(ticks - 1, 12) + 12, 12), 4)
					local mcmd = draw_commands.image_cmd(out)
					mcmd.image = "sprites/multipliers"
					mcmd.frame_index = inst.mult_badge * 3 + pal
					mcmd.frame_w = 16
					mcmd.rel_x = mx / kRefW
					mcmd.rel_y = cam.to_rel_y(def.score_uy)
					sprites[#sprites + 1] = mcmd
				end
			end
		end
	end
end

return ItemSystem
