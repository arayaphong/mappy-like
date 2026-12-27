-- Read the player's current pose for replays and the model renderer.
-- Calls may be skipped or repeated. All animation clocks belong to the actor.
local constants = require "mappy.core.constants"
local draw_commands = require "mappy.core.draw_commands"
local numeric = require "mappy.support.numeric"
local rules = require "mappy.world.mappy_rules"

local kSimStepSec, kTimeEpsilon, kRefW = constants.kSimStepSec, constants.kTimeEpsilon, constants.kRefW
local idiv, imod = numeric.idiv, numeric.imod
local floor, min, max = math.floor, math.min, math.max
local M = {}

function M.in_deep_dip_end(self)
	return self.state_ == "trampoline_rise" and self.dip_from_floor0_ and self.state_sec_ < kTimeEpsilon
end

local function fall_pose(step)
	if step <= 0 then
		return 4
	end
	return imod(idiv(step, 4), 2) ~= 0 and 4 or 5
end

function M.fall_through_pose_steps(self)
	local step = rules.step_at(self.state_sec_)
	local out_step = step
	while out_step < step + 2 and self:fall_through_uy(out_step) + 1e-6 < self.fall_out_uy_ do
		out_step = out_step + 1
	end
	local last = min(step, out_step - 2)
	if self.fall_contact_step_ > 0 then
		return max(0, last - 3)
	end
	return self.fall_pose_count_ + max(0, last - 1)
end

function M.pose_index(self)
	if self.pose_override_ >= 0 then return self.pose_override_ end
	local state = self.state_
	if self.entry_jump_ and state ~= "trampoline_dip" and not self:in_deep_dip_end() then
		return state == "hop_off_ledge" and 8 or 9
	elseif state == "on_floor" then
		return self.moving_visual_ and self.walk_pose_ or rules.kStandPose
	elseif state == "hop_off_ledge" then
		if self.knock_hop_ then return self.arc_dir_ < 0 and rules.kStandPose or 0 end
		return 7
	elseif state == "bounce_to_floor" or state == "wall_rebound" then
		return 7
	elseif state == "door_knockback" then
		return 6
	elseif state == "shaft_fall" then
		return fall_pose(self.fall_pose_base_ + rules.step_at(self.state_sec_))
	elseif state == "fall_through" then
		return fall_pose(self:fall_through_pose_steps())
	elseif state == "trap_fall" then
		return fall_pose(rules.step_at(self.state_sec_))
	elseif state == "trampoline_dip" then
		return self.dip_from_floor0_ and 4 or fall_pose(self.fall_pose_count_)
	elseif state == "ceiling_bounce" then
		return fall_pose(self.ceiling_pose_count_ - 1)
	elseif state == "trampoline_rise" then
		if self:in_deep_dip_end() then return 4 end
		if self.rise_exit_ready_ or self.rise_aim_dir_ ~= 0 then return 7 end
		return fall_pose(self:rise_pose_count())
	end
	return rules.kStandPose
end

-- A planted walking boot shares the idle cell. The entrance jump shares
-- a cell with capture. The state and the capture clock distinguish the acts.
function M.motion(self, sp, held, caught_sec)
	if caught_sec then
		return 6, caught_sec, held or caught_sec == 0
	end
	local state = self.state_
	if state == "door_knockback" then
		return 5, self.state_sec_, held
	elseif state == "on_floor" then
		if self.moving_visual_ then
			return 2, self.walk_sec_, held
		elseif self.pose_override_ == 0 then
			return 2, 0.0, true
		end
		return 1, self.idle_sec_, held
	elseif rules.is_floating(state) then
		if sp == 7 then
			-- Aiming at the exit still precedes the actual jump.
			return 4, 0.0, true
		end
		return 3, self.float_sec_, held
	end
	return 4, self.state_sec_, held
end

local function flip_h(self, sp)
	if self.entry_ledge_enabled_ then return self.facing_right_ end
	local state = self.state_
	if (state == "shaft_fall" or state == "fall_through" or state == "trap_fall")
		and self.state_sec_ + kTimeEpsilon >= kSimStepSec then
		return false
	end
	if (sp == 4 or sp == 5)
		and ((not self.dip_from_floor0_ and (state == "trampoline_dip" or state == "trampoline_rise"))
			or state == "ceiling_bounce") then
		return false
	end
	return self.facing_right_
end

function M.emit_draw(self, out, cam, held, caught_sec)
	if self.state_ == "hidden" then return end
	local screen_x = rules.screen_x(cam, self.wx_, self.entry_ledge_enabled_)
	local sx = floor(screen_x + 1e-6)
	if sx + 16.0 <= 0.0 or sx >= kRefW then return end

	local sp = self:pose_index()
	local cmd = draw_commands.image_cmd(out)
	cmd.image = "sprites/mappy"
	cmd.frame_index = sp
	cmd.frame_w = 16
	cmd.rel_x = sx / kRefW
	cmd.rel_y = cam.to_rel_y(floor(self.uy_ + 1e-6))
	cmd.flip_h = flip_h(self, sp)
	cmd.mappy_act, cmd.motion_sec, cmd.motion_held = self:motion(sp, held or false, caught_sec)
	if cmd.mappy_act == 2 and self.moving_visual_ then
		-- Keep the recorded sprite grid separate from model placement.
		cmd.walk_x = screen_x
		cmd.walk_prev_x = self.previous_walk_x_ or screen_x
		cmd.walk_prev_sec = self.previous_walk_sec_
	end
	out.sprites[#out.sprites + 1] = cmd
end

return M
