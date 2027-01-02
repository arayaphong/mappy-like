-- Assemble the scene draw list and HUD without advancing the simulation.
local constants = require "mappy.core.constants"
local timing = require "mappy.scenes.play.timing"
local kSimStepSec, kTimeEpsilon = constants.kSimStepSec, constants.kTimeEpsilon
local dc = require "mappy.core.draw_commands"
local hud_lib = require "mappy.core.hud"
local kRefW, kRefH, kGridRows = constants.kRefW, constants.kRefH, constants.kGridRows
local c = constants.colors
local floor = math.floor
local steps_of = timing.steps_of
local M = {}

local kReadyBlankSec = 2.0 * kSimStepSec
local kReadyOnlySec = 63.0 * kSimStepSec
local kRespawnHouseSec = 1.0 * kSimStepSec
local kClearBonusBlankStep = 254
local kGameOverViewStep = 2
local kGameOverViewShiftPx = 116.0
local kGameOverTextX = 84.0
local kHurryBannerAnimStepSec = 4.0 * kSimStepSec
local kDemoGameOverX = 97.0
local kDemoGameOverY = 171.0

function M.collect_draw_commands(self, out)
	dc.clear(out)
	local w = self.world_
	local p = self.phase_
	if p == "bonus_round" then
		self.bonus_scene_:collect_draw_commands(out)
		return
	end

	if p == "demo_card" then
		hud_lib.emit_hud(out, w:hud())
		hud_lib.put_stage_text(out.fg_texts, 11, 17, c.kCream, "ROUND " .. w:hud().round_number)
		return
	end

	if p == "demo_entry" then
		local k = steps_of(self.phase_sec_)
		if self.demo_with_map_ and k < timing.kDemoHouseStep then
			hud_lib.emit_hud(out, w:hud())
			return
		end
		if k == 0 then
			local logo = dc.image_cmd(out)
			logo.image = "ui/mappy_logo"
			logo.rel_x = 25.0 / kRefW
			logo.rel_y = 80.0 / kRefH
			out.sprites[#out.sprites + 1] = logo
			local mappy = dc.image_cmd(out)
			mappy.image = "sprites/mappy"
			mappy.frame_index = 3
			mappy.mappy_act, mappy.motion_sec, mappy.motion_held = 2, 6 * kSimStepSec, true
			mappy.frame_w = 16
			mappy.rel_x = 104.0 / kRefW
			mappy.rel_y = 208.0 / kRefH
			out.sprites[#out.sprites + 1] = mappy
			hud_lib.emit_hud(out, hud_lib.hud_state())
			return
		end
		if k < timing.kDemoHouseStep then
			hud_lib.emit_hud(out, hud_lib.hud_state())
			return
		end
	end

	if p == "first_round_entry" and self.entry_stage_ == "black" then
		hud_lib.emit_hud(out, w:hud())
		return
	end

	if p == "round_clear" and self:bonus_round_next() then
		local k = steps_of(self.phase_sec_)
		if k >= kClearBonusBlankStep then
			local hud = hud_lib.copy_hud_state(w:hud())
			hud.show_1up_label = timing.one_up_blink_on(self.play_elapsed_sec_ + self.blink_base_sec_)
			hud_lib.emit_hud(out, hud)
			return
		end
	end

	if p == "respawn_ready" then
		hud_lib.emit_hud(out, w:hud())
		local round_text = "ROUND " .. tostring(w:hud().round_number)
		if self.ready_from_ == "caught_and_death" then
			if self.phase_sec_ + kTimeEpsilon >= kReadyBlankSec then
				hud_lib.put_ready_text(out, out.fg_texts, 7, 13)
			end
			if self.phase_sec_ + kTimeEpsilon >= kReadyOnlySec then
				hud_lib.put_stage_text(out.fg_texts, 11, 17, c.kCream, round_text)
			end
		else
			local k = steps_of(self.phase_sec_)
			if self.ready_from_ ~= "round_clear" or k >= timing.kClearCardStep then
				hud_lib.put_stage_text(out.fg_texts, 11, 17, c.kCream, round_text)
			end
		end
		return
	end

	if p == "respawn_pre_play" and self.phase_sec_ + kTimeEpsilon < kRespawnHouseSec then
		hud_lib.emit_hud(out, w:hud())
		return
	end

	if p == "game_over" then
		local g = steps_of(self.phase_sec_)
		hud_lib.emit_hud(out, w:hud())
		if g <= 0 then
			w:mappy():emit_draw(out, w:camera(), true, timing.kDeathGameOverSec)
			return
		end
		if g >= timing.kGameOverClearStep then
			return
		end
		local shift = (g >= kGameOverViewStep) and 0.0 or -kGameOverViewShiftPx
		local name = out.player_name
		-- Three letters stand over the middle of GAME OVER.
		local name_x = kGameOverTextX + (name and 24.0 or 0.0)
		out.fg_texts[#out.fg_texts + 1] = dc.text_cmd(name or "PLAYER 1", (name_x + shift) / kRefW, 16.0 / kGridRows, c.kGreen)
		out.fg_texts[#out.fg_texts + 1] = dc.text_cmd("GAME OVER", (kGameOverTextX + shift) / kRefW, 18.0 / kGridRows, c.kGreen)
		if g < kGameOverViewStep then
			return
		end
		local view = w:camera():copy()
		view:lock_unclamped(view:scroll_px() - kGameOverViewShiftPx)
		w:emit_cats(out, view)
		return
	end

	-- The actor is parked during capture. The phase clock also stops while
	-- waiting for a power-door wave and keeps running through the final hold.
	local caught_sec = p == "caught_and_death" and self.phase_sec_ or nil
	if self.demo_ and p == "caught_and_death" and self:caught_step() >= timing.kDemoClearStep then
		local last = dc.frame_draw_list()
		w:emit_draw(last, true, caught_sec)
		out.sprites = last.sprites
		hud_lib.emit_hud(out, w:hud())
		return
	end

	w:emit_draw(out, true, caught_sec)
	if self.demo_ and self.demo_game_over_shown_ and p ~= "round_clear" then
		local spinning = p == "caught_and_death" and steps_of(self.phase_sec_) >= self.death_shock_step_
		if not spinning then
			local go = dc.image_cmd(out)
			go.image = "ui/game_over"
			go.rel_x = kDemoGameOverX / kRefW
			go.rel_y = kDemoGameOverY / kRefH
			out.sprites[#out.sprites + 1] = go
		end
	end
	if p == "active_play" and self.hurry_stage_ == 1 and self.hurry_banner_sec_ > kTimeEpsilon then
		local sx = w:camera():world_to_screen_x(self.hurry_banner_wx_)
		if sx + 32.0 > 0.0 and sx < kRefW then
			local hurry = dc.image_cmd(out)
			hurry.image = "ui/hurry"
			hurry.frame_index = floor((self.hurry_banner_sec_ + 3.0 * kHurryBannerAnimStepSec - kSimStepSec)
				/ kHurryBannerAnimStepSec + 1e-6) % 3
			hurry.frame_w = 32
			hurry.rel_x = sx / kRefW
			hurry.rel_y = w:camera().to_rel_y(self.hurry_banner_uy_)
			out.sprites[#out.sprites + 1] = hurry
		end
	end
	if self.show_question_mark_ then
		hud_lib.put_grid_text(out.fg_texts, 25, 30, c.kCream, "?")
		local last = out.fg_texts[#out.fg_texts]
		last.rel_x = last.rel_x - (w:camera():scroll_px() - 232.0) / kRefW
	end
end

function M.current_hud(self)
	local hud = hud_lib.copy_hud_state(self.world_:hud())
	if self.phase_ == "bonus_round" then
		local bs = self.bonus_scene_
		hud.score_1up = bs:score_1up()
		hud.high_score = bs:high_score()
		hud.reserve_lives = bs:reserve_lives()
		hud.bonus_lives_given = bs:bonus_lives_given()
		hud.round_number = bs:round_number()
	end
	return hud
end

return M
