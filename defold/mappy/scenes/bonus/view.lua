-- Sample the bonus course and actor poses without advancing their clocks.
local constants = require "mappy.core.constants"
local dc = require "mappy.core.draw_commands"
local Camera = require "mappy.world.camera"
local idiv = require("mappy.support.numeric").idiv
local hud = require "mappy.scenes.bonus.hud"
local rules = require "mappy.scenes.bonus.rules"

local kSimStepSec, kTimeEpsilon = constants.kSimStepSec, constants.kTimeEpsilon
local kRefW, kRefH = constants.kRefW, constants.kRefH
local floor, max = math.floor, math.max
local band, bxor = bit.band, bit.bxor
local M = {}

local kActorDrawDx = -1.0
local kBalloonDrawDx = 1.0
local kPreStartSpritesSec = 50.0 * kSimStepSec
local kPreStartMappyShownSec = 96.0 * kSimStepSec
local kBalloonBobIntervalSec = 40.0 * kSimStepSec

local function stage_piece(out, cam, frame, width, y, height)
	local cmd = dc.image_cmd(out)
	cmd.image = "house/bonus_stage"
	cmd.frame_index, cmd.frame_w = frame, width
	cmd.src_y, cmd.src_h = y, height
	cmd.rel_x = frame * width / kRefW - cam:scroll_rel_x()
	cmd.rel_y = (16 + y) / kRefH
	out.bg_images[#out.bg_images + 1] = cmd
end

local function emit_course(self, out)
	local cam = self.camera_
	if self.balloons_[1].popped then
		-- Leave the brickwork at y=240. Omit only the left column and foot at y=200..239.
		stage_piece(out, cam, 0, 0, 0, 184)
		stage_piece(out, cam, 0, 0, 224, 32)
		-- Frame 1 of each strip begins at x=width. Cover x=24..383.
		local width = 24
		while width < kRefW do
			stage_piece(out, cam, 1, width, 184, 40)
			width = width * 2
		end
	else
		stage_piece(out, cam, 0, 0, 0, 0)
	end
	local running = self.phase_ == "bonus_playing"
	for _, tr in ipairs(self.trampolines_) do
		tr:emit_draw(out, cam, running)
	end
end

function M.select_mappy_sprite(self)
	local st = self.mappy_state_
	if st == "leap_arc" or st == "wall_rebound" then
		return 7
	end
	return self.mappy_pose_
end

function M.mappy_motion(self)
	local held = self.phase_ ~= "bonus_playing" and self.phase_ ~= "bonus_goro_reveal"
	if self.mappy_state_ == "on_floor" then
		return 1, (self.goro_step_ - rules.kLandingSteps) * kSimStepSec, held
	elseif self.mappy_state_ == "leap_arc" or self.mappy_state_ == "wall_rebound" then
		-- The leap onto the ledge runs on Goro's clock after the last balloon pops.
		local step = self.goro_popped_ and self.goro_step_ or self.arc_step_
		return 4, step * kSimStepSec, held
	end
	return 3, self.play_elapsed_sec_, held
end

local function emit_mappy(self, out)
	if self.phase_ == "bonus_pre_start" and self.phase_sec_ + kTimeEpsilon < kPreStartMappyShownSec then
		return
	end
	local cam = self.camera_
	local mappy_scroll
	if cam:scroll_px() <= 1.0 + 1e-6 then
		mappy_scroll = max(Camera.kPlayerMinScrollPx, self.mappy_wx_ - (rules.kBonusCamLeftStopWx + 1.0))
	else
		mappy_scroll = cam:snapped_scroll_px()
	end
	local msx = self.mappy_wx_ + kActorDrawDx - mappy_scroll
	if msx + 16.0 <= 0.0 or msx >= kRefW then return end
	local cmd = dc.image_cmd(out)
	cmd.image = "sprites/mappy"
	cmd.frame_index = self:select_mappy_sprite()
	cmd.frame_w = 16
	cmd.rel_x = msx / kRefW
	cmd.rel_y = Camera.to_rel_y(self.mappy_uy_)
	cmd.flip_h = self.mappy_facing_right_
	cmd.mappy_act, cmd.motion_sec, cmd.motion_held = self:mappy_motion()
	out.sprites[#out.sprites + 1] = cmd
end

local function emit_goro(self, out)
	local p = self.phase_
	local gsx = self.camera_:sprite_to_screen_x(self.goro_wx_ + kBalloonDrawDx)
	if gsx + 16.0 <= 0.0 or gsx >= kRefW then return end
	local cmd = dc.image_cmd(out)
	cmd.image = "sprites/goro"
	-- Goro stays seated behind the face balloon even when time runs out.
	local seated = not self.goro_popped_ or self.goro_step_ < 2
	cmd.goro_act = seated and 1 or 3
	cmd.goro_right = false
	cmd.motion_held = p ~= "bonus_playing" and p ~= "bonus_goro_reveal"
	local step = self.goro_popped_ and self.goro_step_ or 0
	cmd.motion_sec = seated and self.play_elapsed_sec_ + step * kSimStepSec or (step - 2) * kSimStepSec
	if p == "bonus_playing" or (p == "bonus_goro_reveal" and self.goro_step_ < 2) then
		cmd.frame_index = 8
	else
		cmd.frame_index = 5 - band(idiv(max(0, self.goro_step_ - 2), 4), 1)
	end
	cmd.frame_w = 16
	cmd.rel_x = gsx / kRefW
	cmd.rel_y = Camera.to_rel_y(self.goro_uy_)
	out.sprites[#out.sprites + 1] = cmd
end

local function emit_balloons(self, out)
	local cam = self.camera_
	-- A continuous clock through the countdown, play and Goro's reveal.
	local motion_sec = self.scene_sec_ - rules.kIntroTotalSec - rules.kPreStartSec
	local bob_sec = max(0.0, self.play_elapsed_sec_ - kSimStepSec)
	local bob = band(floor(bob_sec / kBalloonBobIntervalSec + 1e-6), 1)
	for _, b in ipairs(self.balloons_) do
		if not b.popped then
			local sx = cam:sprite_to_screen_x(b.wx + kBalloonDrawDx)
			local cull_w = b.is_goro and 19.0 or 16.0
			if not (sx + cull_w <= 0.0 or sx >= kRefW) then
				local cmd = dc.image_cmd(out)
				cmd.image = b.is_goro and "sprites/balloon_goro" or "sprites/balloon_red"
				cmd.frame_index = b.is_goro and bob or bxor(bob, b.first_frame)
				cmd.motion_sec = motion_sec + b.first_frame * kBalloonBobIntervalSec
				cmd.frame_w = b.is_goro and 32 or 16
				cmd.rel_x = sx / kRefW
				cmd.rel_y = Camera.to_rel_y(b.uy)
				out.sprites[#out.sprites + 1] = cmd
			end
		end
	end
end

function M.collect_draw_commands(self, out)
	dc.clear(out)
	hud.emit_hud(self, out)
	local p = self.phase_
	if p == "bonus_intro" then
		hud.emit_intro(out, self.phase_sec_)
		return
	end

	-- On the first tally step the course has cleared but the actors and
	-- remaining balloons are still visible. The earnings card follows.
	if p ~= "bonus_tally" then
		emit_course(self, out)
	elseif self:tally_step() ~= 0 then
		self:emit_tally(out)
		return
	end
	if p == "bonus_pre_start" and self.phase_sec_ + kTimeEpsilon < kPreStartSpritesSec then
		return
	end
	emit_mappy(self, out)
	if p == "bonus_playing" or p == "bonus_goro_reveal" or p == "bonus_end_pause"
			or (p == "bonus_tally" and self.goro_popped_) then
		emit_goro(self, out)
	end
	emit_balloons(self, out)
end

return M
