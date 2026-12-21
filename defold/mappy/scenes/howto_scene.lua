-- Port of reimpl/src/scenes/howto_scene.hpp / howto_scene.cpp: the attract-mode how-to tutorial.
-- A thin director: feeds scripted input, tutorial pauses and overlays into the shared world.

local constants = require "mappy.core.constants"
local dc = require "mappy.core.draw_commands"
local control_events = require "mappy.core.control_events"
local mansion_layout = require "mappy.world.mansion_layout"
local MansionWorld = require "mappy.world.mansion_world"

local kSimStepSec, kTimeEpsilon = constants.kSimStepSec, constants.kTimeEpsilon
local kRefW, kRefH = constants.kRefW, constants.kRefH
local kGridCols, kGridRows = constants.kGridCols, constants.kGridRows
local c = constants.colors
local max, min = math.max, math.min

local kLogoUx = 25.0
local kLogoUy = 80.0

-- Stage (enum class Stage, in its order).
local S = {
	IntroHold = 0, WalkToLeftShaft = 1, TrampolineTextHold = 2, LeftTrampBounce = 3,
	LandScoreHold = 4, PostTrampGap = 5, DoorIntro = 6, MeowkyApproach = 7, DoorSlamHold = 8,
	PostDoorWalk = 9, WalkToPowerDoor = 10, MicrowaveDemo = 11, Floor1Collect = 12,
	RightShaftBounce = 13, Floor2Collect = 14, CopyrightHold = 15,
}
local kStageSteps = { [0] = 63, 65, 47, 29, 91, 31, 32, 58, 102, 76, 38, 267, 271, 70, 237, 181 }

local function stage_duration_sec(s)
	return kStageSteps[s] * kSimStepSec
end

local kMilestones = {
	1.0 * kSimStepSec, 2.0 * kSimStepSec, 3.0 * kSimStepSec, 5.0 * kSimStepSec,
	13.0 * kSimStepSec, 36.0 * kSimStepSec, 48.0 * kSimStepSec, 74.0 * kSimStepSec,
	75.0 * kSimStepSec, 195.0 * kSimStepSec, 206.0 * kSimStepSec, 246.0 * kSimStepSec,
}

local function emit_tutorial_text(out, cam, title_text, title_col, score_num, green_subtext, green_col, show_copyright)
	local sx_rel = cam:scroll_rel_x()
	local t = out.bg_texts
	if title_text then
		t[#t + 1] = dc.text_cmd(title_text, title_col / kGridCols - sx_rel, 19.0 / kGridRows, c.kIceWhite)
	end
	if score_num then
		t[#t + 1] = dc.text_cmd(score_num, 10.0 / kGridCols - sx_rel, 21.0 / kGridRows, c.kYellow)
		t[#t + 1] = dc.text_cmd("PTS.", 13.0 / kGridCols - sx_rel, 21.0 / kGridRows, c.kGreen)
	end
	if green_subtext then
		t[#t + 1] = dc.text_cmd(green_subtext, green_col / kGridCols - sx_rel, 21.0 / kGridRows, c.kGreen)
	end
	if show_copyright then
		t[#t + 1] = dc.text_cmd("\194\169 1983 NAMCO", 20.0 / kGridCols - sx_rel, 18.0 / kGridRows, c.kIceWhite)
		t[#t + 1] = dc.text_cmd("ALL RIGHTS RESERVED", 17.0 / kGridCols - sx_rel, 20.0 / kGridRows, c.kIceWhite)
		local namco = dc.image_cmd()
		namco.image = "ui/namco_logo"
		namco.rel_x = 23.0 / kGridCols - sx_rel
		namco.rel_y = 22.0 / kGridRows
		out.bg_images[#out.bg_images + 1] = namco
	end
end

local HowtoScene = {}
HowtoScene.__index = HowtoScene

function HowtoScene.new()
	local self = setmetatable({ world_ = MansionWorld.new() }, HowtoScene)
	self.stage_ = S.IntroHold
	self.stage_sec_ = 0.0
	self.finished_ = false
	self.microwave_stepped_back_ = false
	self.floor1_pause_applied_ = false
	self.items_revealed_ = false
	self.meowky_idx_ = 0
	return self
end

function HowtoScene:name() return "howto" end
function HowtoScene:is_finished() return self.finished_ end

function HowtoScene:reset()
	local w = self.world_
	w:reset_timers()
	w:load(mansion_layout.make_howto_layout())
	w:hud().score_enabled = false
	w:items():set_visible(false)
	w:camera():lock_at(1.0)
	self.stage_ = S.IntroHold
	self.stage_sec_ = 0.0
	self.finished_ = false
	self.microwave_stepped_back_ = false
	self.floor1_pause_applied_ = false
	self.items_revealed_ = false
	self.meowky_idx_ = 0
end

function HowtoScene:on_enter_stage(s)
	local w = self.world_
	local m = w:mappy()
	if s == S.WalkToLeftShaft then
		m:spawn(41.0, 176.0, false, 2)
		m:set_moving_visual(true)
		m:set_walk_anim(0, 1)
		m:set_pose_override(0)
	elseif s == S.TrampolineTextHold then
		w:set_frozen(true)
	elseif s == S.LeftTrampBounce then
		w:set_frozen(false)
	elseif s == S.LandScoreHold then
		m:set_pose_override(0)
	elseif s == S.PostTrampGap then
		m:clear_pose_override()
	elseif s == S.DoorIntro then
		w:doors()[2]:enable_flashing(true)
		w:door_timer():set_running(true)
	elseif s == S.MeowkyApproach then
		self.meowky_idx_ = w:spawn_cat("meowky", 144.0, 240.0, false)
	elseif s == S.DoorSlamHold then
		w:open_door(0)
	elseif s == S.PostDoorWalk then
		m:set_walk_anim(1, 1)
		m:set_pose_override(1)
	elseif s == S.WalkToPowerDoor then
		w:camera():unlock()
		m:clear_pose_override()
		m:set_moving_visual(true)
		m:nudge_x(1.0)
		w:camera():follow(m:wx())
		m:set_walk_anim(5, 0)
		if self.meowky_idx_ < #w:cats() then
			w:cats()[self.meowky_idx_ + 1]:nudge_x(1.0)
		end
	elseif s == S.MicrowaveDemo then
		m:set_pose_override(1)
		w:open_door(1)
	elseif s == S.Floor1Collect then
		m:spawn(142.0, 240.0, true, 0)
		m:set_moving_visual(true)
		w:camera():follow(142.0)
		m:set_walk_anim(3, 0)
	elseif s == S.Floor2Collect then
		m:set_pose_override(0)
		m:set_walk_anim(1, 1)
	elseif s == S.CopyrightHold then
		m:clear_pose_override()
	end
end

local function input(move_x)
	local p = control_events.player_input()
	p.move_x = move_x
	return p
end

function HowtoScene:current_input()
	local s, t = self.stage_, self.stage_sec_
	if s == S.WalkToLeftShaft then
		return input((t + kTimeEpsilon < 13.0 * kSimStepSec) and -1 or 0)
	elseif s == S.TrampolineTextHold or s == S.LeftTrampBounce then
		return input(1)
	elseif s == S.PostDoorWalk then
		return input((t + kTimeEpsilon < 74.0 * kSimStepSec) and 1 or 0)
	elseif s == S.WalkToPowerDoor then
		return input((t + kTimeEpsilon < 36.0 * kSimStepSec) and 1 or 0)
	elseif s == S.Floor1Collect then
		return input(1)
	elseif s == S.RightShaftBounce then
		return input((t + kTimeEpsilon >= 48.0 * kSimStepSec) and -1 or 0)
	elseif s == S.Floor2Collect then
		return input((t + kTimeEpsilon < 206.0 * kSimStepSec) and -1 or 0)
	end
	return input(0)
end

function HowtoScene:advance_step(step_sec)
	local w = self.world_
	local m = w:mappy()
	local s = self.stage_
	local next_sec = self.stage_sec_ + step_sec
	if s == S.WalkToLeftShaft then
		if next_sec + kTimeEpsilon >= 3.0 * kSimStepSec then
			m:clear_pose_override()
		elseif next_sec + kTimeEpsilon >= 2.0 * kSimStepSec then
			m:set_pose_override(1)
		end
	elseif s == S.TrampolineTextHold then
		if next_sec + kTimeEpsilon >= stage_duration_sec(s) then
			w:set_frozen(false)
		end
	elseif s == S.LandScoreHold then
		if next_sec + kTimeEpsilon >= 1.0 * kSimStepSec then
			m:clear_pose_override()
		end
	elseif s == S.PostDoorWalk then
		if next_sec + kTimeEpsilon >= 75.0 * kSimStepSec then
			m:set_pose_override(0)
		elseif next_sec + kTimeEpsilon >= 2.0 * kSimStepSec then
			m:clear_pose_override()
		end
	elseif s == S.MicrowaveDemo then
		if not self.microwave_stepped_back_ and next_sec + kTimeEpsilon >= 1.0 * kSimStepSec then
			self.microwave_stepped_back_ = true
			m:spawn(141.0, 240.0, false, 0)
			m:set_pose_override(1)
		end
		if not self.items_revealed_ and next_sec + kTimeEpsilon >= 246.0 * kSimStepSec then
			self.items_revealed_ = true
			w:items():set_visible(true)
		end
	elseif s == S.Floor1Collect then
		if next_sec + kTimeEpsilon >= 195.0 * kSimStepSec and not self.floor1_pause_applied_ then
			self.floor1_pause_applied_ = true
			m:nudge_x(-1.0)
		end
	elseif s == S.Floor2Collect then
		if next_sec + kTimeEpsilon >= 206.0 * kSimStepSec then
			m:clear_pose_override()
		elseif next_sec + kTimeEpsilon >= 2.0 * kSimStepSec then
			m:clear_pose_override()
		elseif next_sec + kTimeEpsilon >= 1.0 * kSimStepSec then
			m:set_pose_override(1)
		end
	end
	w:step(step_sec, self:current_input())
	self.stage_sec_ = self.stage_sec_ + step_sec
end

function HowtoScene:advance(dt_sec)
	if self.finished_ or dt_sec <= 0.0 then
		return max(0.0, dt_sec)
	end
	self.world_:advance_timers(dt_sec)
	local remaining = dt_sec
	while remaining > kTimeEpsilon and not self.finished_ do
		local dur_sec = stage_duration_sec(self.stage_)
		local need_sec = max(0.0, dur_sec - self.stage_sec_)
		local step_sec = min(remaining, need_sec, kSimStepSec)
		for _, b in ipairs(kMilestones) do
			if b > self.stage_sec_ + kTimeEpsilon then
				step_sec = min(step_sec, b - self.stage_sec_)
				break
			end
		end
		if step_sec <= kTimeEpsilon then
			break
		end
		self:advance_step(step_sec)
		remaining = max(0.0, remaining - step_sec)
		if self.stage_sec_ + kTimeEpsilon >= dur_sec then
			self.stage_sec_ = 0.0
			if self.stage_ == S.CopyrightHold then
				self.finished_ = true
				break
			end
			self.stage_ = self.stage_ + 1
			self:on_enter_stage(self.stage_)
		end
	end
	return self.finished_ and remaining or 0.0
end

function HowtoScene:drain_sfx(out)
	self.world_:drain_sfx(out)
end

function HowtoScene:collect_draw_commands(out)
	dc.clear(out)
	local logo = dc.image_cmd()
	logo.image = "ui/mappy_logo"
	logo.rel_x = kLogoUx / kRefW
	logo.rel_y = kLogoUy / kRefH
	out.sprites[#out.sprites + 1] = logo

	self.world_:emit_draw(out, true)

	local title_text, title_col, score_num, green_sub, green_col, show_copyright = nil, 5, nil, nil, 12, false
	local s, t = self.stage_, self.stage_sec_
	if s == S.TrampolineTextHold or s == S.LeftTrampBounce then
		title_text = "JUMP ON TRAMPOLINE"
	elseif s == S.LandScoreHold then
		title_text = "JUMP ON TRAMPOLINE"
		score_num = "10"
	elseif s == S.DoorIntro or s == S.MeowkyApproach then
		title_text = "WHEN HIT BY DOOR"
	elseif s == S.DoorSlamHold then
		title_text = "WHEN HIT BY DOOR"
		if t + kTimeEpsilon >= 11.0 * kSimStepSec then
			score_num = "50"
		end
	elseif s == S.MicrowaveDemo then
		if t + kTimeEpsilon < 214.0 * kSimStepSec then
			title_text = "MICROWAVE"
			title_col = 14
		end
		if t + kTimeEpsilon >= 122.0 * kSimStepSec and t + kTimeEpsilon < 214.0 * kSimStepSec then
			green_sub = "MYSTERY SCORE"
		end
	elseif s == S.CopyrightHold then
		show_copyright = true
	end
	emit_tutorial_text(out, self.world_:camera(), title_text, title_col, score_num, green_sub, green_col, show_copyright)
end

return HowtoScene
