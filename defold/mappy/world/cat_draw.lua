-- Convert a cat's current state to its replay sprite and model pose.
-- Sampling can happen more than once per step or not at all. Only emit writes
-- to the draw list. None of these functions advances or changes the actor.
local constants = require "mappy.core.constants"
local draw_commands = require "mappy.core.draw_commands"
local numeric = require "mappy.support.numeric"
local rules = require "mappy.world.cat_rules"

local kSimStepSec, kRefW = constants.kSimStepSec, constants.kRefW
local idiv, imod = numeric.idiv, numeric.imod
local floor, abs, max = math.floor, math.abs, math.max
local band = bit.band
local M = {}

local kTrapStunnedFrame = 8
local kGoroSurpriseFrame = 10
local kGoroSignFrame = 11
local kGoroSignWalkFrame = 12

-- All four roof openings and the central trampoline share this world axis.
local kRoofCenterWx = 228.0
local kRoofTopUy, kRoofBottomUy = 24.0, 64.0

function M.select_sprite_frame(cat)
	local st = cat.state_
	if cat.control_mode_ ~= "live" then
		if st == "door_knockback" or st == "stunned" or st == "swept_by_wave" then
			return 6
		end
		local k = floor(cat.state_sec_ / kSimStepSec + 1e-6)
		if k == 2 then
			return 1
		end
		if k < 3 then
			return 0
		end
		return band(idiv(k - 3, 4), 1)
	end

	if st == "bell_stunned" then
		return cat.frozen_frame_
	end
	if st == "trap_stunned" then
		return kTrapStunnedFrame
	end
	if cat.surprise_sec_ > 1e-9 and st == "idle" then
		return kGoroSurpriseFrame
	end
	if cat.sitting_pose_ then
		return 8
	end
	if st == "swept_by_wave" or st == "chimney_wait" then
		return cat.frozen_frame_
	elseif st == "door_knockback" or st == "stunned" then
		return cat.bumped_ and 8 or 6
	elseif st == "blinking" then
		local blink_ticks = floor(cat.state_sec_ / kSimStepSec + 1e-6)
		local remaining = rules.kBlinkSteps - blink_ticks
		local dark = blink_ticks > 0 and remaining > 0 and imod(idiv(remaining, 4), 2) == 0
		if cat.bumped_ then
			return (dark and cat.kind_ == "meowky") and 10 or 8
		end
		return dark and 9 or 6
	elseif st == "hop_off_ledge" then
		if cat.hop_from_knock_ then
			return cat.knock_dir_ < 0 and 1 or 0
		end
		return 7
	elseif st == "ceiling_bounce" then
		if cat.ceil_from_plain_rise_ then
			return cat.anim_pose_
		end
		return 7
	elseif st == "aimed_rise" or st == "wall_rebound" or st == "bounce_to_floor" then
		return 7
	elseif st == "shaft_fall" or st == "trap_fall" or st == "trampoline_dip" or st == "trampoline_rise" then
		if cat.chimney_rest_sec_ <= 0.0 then
			return cat.anim_pose_
		end
		local step = floor(cat.anim_sec_ / (4.0 * kSimStepSec) + 1e-6)
		return 4 + band(step, 1)
	elseif st == "idle" or st == "walk" then
		return cat.anim_pose_
	end
	return 0
end

-- The two rigs share a movement clock but have different clip orders.
local goro_clips = { sit = 1, walk = 2, float = 3, leap = 4, hit = 5, sign = 6, speed = constants.kGoroWalkSpeedPxPerSec }
local meowky_clips = { walk = 1, float = 2, leap = 3, hit = 4, speed = constants.kMeowkyWalkSpeedPxPerSec }

-- Action, clip time, mirror, hold, optional interpolation rate.
local function cat_motion(cat, frame, held, game_over)
	local st = cat.state_
	if (cat:is_swept() or st == "bell_stunned") and cat.frozen_act_ then
		return cat.frozen_act_, cat.frozen_sec_, cat.frozen_right_, true
	end
	local goro = cat.kind_ == "goro"
	local clips = goro and goro_clips or meowky_clips
	-- Cells 8/10 are Goro sitting or surprised, but a second pair of
	-- knockdown/blink cells for Meowky after a bump or a trap.
	local hit = frame == 6 or frame == 9 or (not goro and (frame == 8 or frame == 10))
	if goro and st == "idle" and cat.surprise_sec_ > kSimStepSec + 1e-9 then
		return clips.sign, rules.kGoroSurpriseSec - cat.surprise_sec_, false, held
	elseif st == "walk" and not hit then
		local rate = (game_over and rules.kGameOverWalkSpeedPxPerSec or cat.walk_speed_px_per_sec_) / clips.speed
		-- A speed change must not retime steps already taken.
		local sec = cat.control_mode_ == "live" and cat.walk_sec_ or cat.anim_sec_ * rate
		return clips.walk, sec, cat.move_dir_ > 0, held, not held and rate ~= 1 and rate or nil
	elseif st == "hop_off_ledge" or frame == 7 then
		return clips.leap, cat.state_sec_, cat.arc_dir_ > 0, held or st == "aimed_rise"
	elseif goro and (frame == 8 or frame == kGoroSurpriseFrame) then
		if cat.chimney_rest_sec_ > 0 then
			return clips.sit, rules.kGoroChimneyRestSec - cat.chimney_rest_sec_, false, held
		elseif cat.ai_goal_ == "hiding_behind_item" then
			return clips.sit, cat.goro_hide_duration_sec_ - cat.hide_timer_sec_, false, held
		end
		return clips.sit, 0, false, true
	elseif frame == 4 or frame == 5 then
		return clips.float, cat.float_sec_, false, held or not rules.is_floating(st)
	elseif hit then
		-- Fit only the middle stun phase to the difficulty or trap duration.
		-- Preserve impact, blink and the final visible pose after recovery.
		local t = max(0, cat.state_sec_)
		local rate, right = nil, cat.facing_right_
		if st == "stunned" or st == "trap_stunned" then
			local speed = rules.kStunDurationSec / (st == "trap_stunned" and rules.kTrapStunSec or cat.stun_duration_sec_)
			t = rules.kKnockbackDurationSec + t * speed
			if cat.control_mode_ == "scripted" then held = true end
			if not held and speed ~= 1 then rate = speed end
		elseif st == "blinking" then
			t = rules.kKnockbackDurationSec + rules.kStunDurationSec + t
		elseif st ~= "door_knockback" then
			t = rules.kKnockbackDurationSec + rules.kStunDurationSec + rules.kBlinkDurationSec
			right = cat.anim_flip_
			held = true
		end
		return clips.hit, t, right, held, rate
	end
	return clips.walk, 0, cat.move_dir_ > 0, true
end

-- Sample before changing state. A wave carries a visible body even during
-- a blink, but leaves the score sign where it was awarded.
function M.frozen_pose(cat, cause)
	local frame
	if cause == "wave" and cat.state_ == "blinking" then
		frame = cat.bumped_ and 8 or 6
	else
		frame = M.select_sprite_frame(cat)
	end
	local act, sec, right = cat_motion(cat, frame, true)
	if act == goro_clips.sign then act, sec = goro_clips.sit, 0 end
	return frame, act, sec, right
end

-- Keep the original sprite command for replay and collision checks. The
-- foreground roof masks the model once it is below the ridge.
local function align_roof_entry(cat, cmd, cam, wx, uy)
	local st = cat.state_
	if st == "chimney_wait" or (cat.chimney_drop_ and st == "shaft_fall" and uy < kRoofTopUy) then
		cmd.roof_hidden = true
		return
	end
	if not cat.chimney_drop_ or uy >= kRoofBottomUy + 16 then return end
	if st ~= "shaft_fall" and st ~= "idle" and st ~= "walk" then return end

	-- Restore normal placement over one body height below the arch. The
	-- bell roof has a floor inside the window, so cats can also leave sideways.
	local weight = 1 - max(0, (uy - kRoofBottomUy) / 16, abs(wx - rules.kChimneyDropWx) / 8)
	if weight > 0 then
		local center = cam:world_to_screen_x(kRoofCenterWx)
		cmd.roof_offset_x = (center - (cam:sprite_to_screen_x(rules.kChimneyDropWx) + 8)) * weight
	end
end

-- A cat knocked by a door or by the power burst: seconds since the hit, for the arc of its
-- flight and the stars over its head. They stop when it starts to blink, soon to get up.
local function dazed(cat)
	local st = cat.state_
	if st == "door_knockback" then
		return max(0, cat.state_sec_), false
	elseif st == "stunned" then
		return rules.kKnockbackDurationSec + cat.state_sec_ + cat.lying_sec_, false
	elseif st == "blinking" then
		return rules.kKnockbackDurationSec + cat.stun_duration_sec_, true
	end
end

-- The sign can stay on screen after its owner is out of view.
local function emit_sign(cat, out, cam)
	if cat.surprise_sec_ <= kSimStepSec + 1e-9 or cat.surprise_sec_ > rules.kGoroSurpriseSec + 1e-9 then return end
	local sx = cam:sprite_to_screen_x(cat.sign_wx_)
	if sx + 16 <= 0 or sx >= kRefW then return end
	local sign = draw_commands.image_cmd(out)
	sign.image = "sprites/goro"
	sign.frame_index = cat.state_ == "idle" and kGoroSignFrame or kGoroSignWalkFrame
	sign.frame_w = 16
	sign.rel_x = sx / kRefW
	sign.rel_y = cam.to_rel_y(cat.sign_uy_)
	out.sprites[#out.sprites + 1] = sign
	return sign
end

local function sprite_flip(cat, live)
	if not live then return cat.facing_right_ end
	if cat:is_swept() then return cat.frozen_flip_ end
	local st = cat.state_
	if st == "walk" or st == "hop_off_ledge" or st == "shaft_fall"
		or st == "trap_fall" or st == "trampoline_dip" or st == "trampoline_rise" then
		return cat.anim_flip_
	end
	return cat.facing_right_
end

function M.emit(cat, out, cam, held, game_over)
	local st = cat.state_
	if st == "inactive" then
		return
	end
	local live = cat.control_mode_ == "live"
	local sign = emit_sign(cat, out, cam)
	local draw_wx = live and floor(cat.wx_ + 1e-6) or cat.wx_
	local draw_uy = live and floor(cat.uy_ + 1e-6) or cat.uy_
	local sx = cam:sprite_to_screen_x(draw_wx)
	if sx + 16.0 <= 0.0 or sx >= kRefW then
		return
	end
	local frame = M.select_sprite_frame(cat)
	if frame < 0 then
		return
	end
	local cmd = draw_commands.image_cmd(out)
	cmd.image = (cat.kind_ == "goro") and "sprites/goro" or "sprites/meowky"
	cmd.frame_index = frame
	cmd.frame_w = 16
	if live then align_roof_entry(cat, cmd, cam, draw_wx, draw_uy) end
	cmd.rel_x = sx / kRefW
	cmd.rel_y = cam.to_rel_y(draw_uy)
	cmd.flip_h = sprite_flip(cat, live)
	local act, sec, right, hold, rate = cat_motion(cat, frame, held or false, game_over)
	cmd.motion_sec, cmd.motion_held, cmd.motion_rate = sec, hold, rate
	local clips = cat.kind_ == "goro" and goro_clips or meowky_clips
	cmd.daze_sec, cmd.daze_still = dazed(cat)
	if cmd.daze_sec and held then cmd.daze_still = true end
	if cat.charm_sec_ then
		cmd.charm_sec, cmd.charm_left_sec = cat.charm_sec_, cat.charm_left_sec_
		cmd.charm_held = held or false
		cmd.thinking = cat.turned_dir_ ~= nil and st == "idle"
	end
	if live and act == clips.walk then
		-- Keep rel_x on the recorded sprite grid. Only the model uses the
		-- fractional position and the start of the current step.
		cmd.walk_x = sx + (cat.wx_ - draw_wx)
		cmd.walk_prev_sec = cat.previous_walk_sec_
	end
	if cat.kind_ == "goro" then
		cmd.goro_act, cmd.goro_right = act, right
		-- The G06 model carries its own sign. Keep the command for replays.
		if sign and act == goro_clips.sign then sign.goro_sign = true end
	else
		cmd.meowky_act, cmd.meowky_right = act, right
		if st == "trap_stunned" then
			-- Falling can advance slightly beyond the floor. Seat the model
			-- on it without changing the position used by physics and replays.
			cmd.meowky_floor_offset = cat.trap_land_uy_ - draw_uy
		end
	end
	out.sprites[#out.sprites + 1] = cmd
end

return M
