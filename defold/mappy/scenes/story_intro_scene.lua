-- the game-start story
-- parade ("NOW ON TO THE STORY / PLAYER 1  READY!").

local event_queue = require "mappy.core.event_queue"
local constants = require "mappy.core.constants"
local dc = require "mappy.core.draw_commands"
local hud_lib = require "mappy.core.hud"
local numeric = require "mappy.support.numeric"

local kSimStepSec, kTimeEpsilon = constants.kSimStepSec, constants.kTimeEpsilon
local kRefW, kRefH = constants.kRefW, constants.kRefH
local c = constants.colors
local lround = numeric.lround
local floor, max = math.floor, math.max

local kTotalSec = 259.0 * kSimStepSec
local kMusicTriggerSec = 1.0 * kSimStepSec
local kWalkStartSec = 3.0 * kSimStepSec
local kFastSpeedPxPerSec = constants.kMappyWalkSpeedPxPerSec
local kSlowSpeedPxPerSec = constants.kMeowkyWalkSpeedPxPerSec
local kWalkCycle = { [0] = 0, 0, 0, 2, 3, 3, 3, 1, 2, 2, 2, 0, 1, 1, 1, 3 }

local StoryIntroScene = {}
StoryIntroScene.__index = StoryIntroScene

function StoryIntroScene.new()
	local self = setmetatable({ high_score_ = 20000 }, StoryIntroScene)
	self:reset()
	return self
end

function StoryIntroScene:name() return "story-intro" end
function StoryIntroScene:is_finished() return self.finished_ end
function StoryIntroScene:set_high_score(high_score) self.high_score_ = high_score end

function StoryIntroScene:reset()
	self.elapsed_sec_ = 0.0
	self.music_triggered_ = false
	self.finished_ = false
	self.pending_sfx_ = {}
end

function StoryIntroScene:advance(dt_sec)
	if dt_sec <= 0.0 or self.finished_ then
		return max(0.0, dt_sec)
	end
	self.elapsed_sec_ = self.elapsed_sec_ + dt_sec
	if not self.music_triggered_ and self.elapsed_sec_ + kTimeEpsilon >= kMusicTriggerSec then
		self.pending_sfx_[#self.pending_sfx_ + 1] = "bgm_story_intro"
		self.music_triggered_ = true
	end
	if self.elapsed_sec_ + kTimeEpsilon >= kTotalSec then
		local rem = max(0.0, self.elapsed_sec_ - kTotalSec)
		self.finished_ = true
		return rem
	end
	return 0.0
end

function StoryIntroScene:set_reserve_lives(lives) self.reserve_lives_ = lives end

function StoryIntroScene:collect_draw_commands(out)
	dc.clear(out)
	local hud = hud_lib.hud_state()
	hud.high_score = self.high_score_
	hud.show_lives = true
	hud.reserve_lives = self.reserve_lives_ or 2
	hud.round_number = 1
	hud_lib.emit_hud(out, hud)

	local step = floor(self.elapsed_sec_ / kSimStepSec + 1e-6)
	if step == 0 or step >= 257 then
		return
	end
	local strip = dc.image_cmd()
	strip.image = "house/foundation"
	strip.frame_index = 0
	strip.frame_w = 224
	strip.rel_x = -1.0 / kRefW
	strip.rel_y = 256.0 / kRefH
	out.bg_images[#out.bg_images + 1] = strip

	hud_lib.put_stage_text(out.bg_texts, 4, 13, c.kYellow, "NOW ON TO THE STORY")
	hud_lib.put_ready_text(out, out.bg_texts, 6, 17)

	if step >= 3 then
		local walk_sec = self.elapsed_sec_ - kWalkStartSec
		local n = step - 3
		local anim_idx = (n < 2) and 0 or kWalkCycle[(n + 5) % 16]
		local function emit_walker(sheet, ux)
			if lround(ux) <= -16 then
				return
			end
			local cmd = dc.image_cmd()
			cmd.image = sheet
			cmd.frame_index = anim_idx
			cmd.frame_w = 16
			cmd.rel_x = ux / kRefW
			cmd.rel_y = 240.0 / kRefH
			cmd.motion_sec, cmd.motion_held = max(0, walk_sec), false
			if sheet == "sprites/mappy" then
				cmd.mappy_act = 2
			elseif sheet == "sprites/goro" then
				cmd.goro_act, cmd.goro_right = 2, false
			elseif sheet == "sprites/meowky" then
				cmd.meowky_act, cmd.meowky_right = 1, false
			end
			out.sprites[#out.sprites + 1] = cmd
		end
		emit_walker("sprites/mappy", 201.0 - walk_sec * kFastSpeedPxPerSec)
		emit_walker("sprites/goro", 167.0 - walk_sec * kFastSpeedPxPerSec)
		emit_walker("sprites/meowky", (111.0 - 0.376) - walk_sec * kSlowSpeedPxPerSec)
		emit_walker("sprites/meowky", (87.0 - 0.376) - walk_sec * kSlowSpeedPxPerSec)
		emit_walker("sprites/meowky", (63.0 - 0.376) - walk_sec * kSlowSpeedPxPerSec)
	end
end

function StoryIntroScene:drain_sfx(out)
	event_queue.drain(self.pending_sfx_, out)
end

return StoryIntroScene
