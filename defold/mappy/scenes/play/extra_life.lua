-- The last life is gone and the player owns an extra one: use it now, or keep it and go back
-- to the map (docs/world-map-plan.md, D107).
local constants = require "mappy.core.constants"
local dc = require "mappy.core.draw_commands"
local hud_lib = require "mappy.core.hud"
local kSimStepSec, kTimeEpsilon = constants.kSimStepSec, constants.kTimeEpsilon
local kRefW, kRefH = constants.kRefW, constants.kRefH
local c = constants.colors
local min = math.min
local M = {}

-- The door is often still being pushed at the moment of the catch.
local kQuietSec = 31.0 * kSimStepSec

-- Once in each visit to a round, and only while there is one to use.
function M.can_ask(self)
	return self.single_round_ and self.extra_lives_ > 0 and not self.extra_life_used_
end

function M.begin_ask(self)
	self:change_phase("extra_life_ask")
	self.ask_yes_, self.ask_held_move_ = true, self.live_move_x_
	self.door_pulse_pending_ = false
end

local function use(self)
	self.extra_lives_, self.extra_life_used_ = self.extra_lives_ - 1, true
	self.extra_life_event_ = "used"
	local w = self.world_
	w:hud().extra_lives = self.extra_lives_
	w:queue_sfx("sfx_extra_life")
	-- On in the same mansion, as after any other lost life.
	self:change_phase("caught_and_death")
	self:change_phase("respawn_ready")
end

function M.step_extra_life_ask(self, remaining)
	local step_dt = min(remaining, kSimStepSec)
	self.phase_sec_ = self.phase_sec_ + step_dt
	local move, pushed = self.live_move_x_, self.door_pulse_pending_
	self.door_pulse_pending_ = false
	if self.phase_sec_ > kQuietSec + kTimeEpsilon then
		if move ~= 0 and move ~= self.ask_held_move_ then self.ask_yes_ = move < 0 end
		if pushed then
			if self.ask_yes_ then use(self) else self:begin_game_over() end
		end
	end
	self.ask_held_move_ = move
	return remaining - step_dt
end

local function put_text(out, x, y, color, text)
	out.fg_texts[#out.fg_texts + 1] = dc.text_cmd(text, x / kRefW, y / kRefH, color, out.fg_texts)
end

local function put_badge(out, image, x, y)
	local cmd = dc.image_cmd(out)
	cmd.image, cmd.rel_x, cmd.rel_y = image, x / kRefW, y / kRefH
	out.hud_images[#out.hud_images + 1] = cmd
end

function M.draw(self, out)
	hud_lib.emit_hud(out, self.world_:hud())
	put_text(out, 52, 104, c.kCyan, "USE EXTRA LIFE?")
	local left = 112 - self.extra_lives_ * 10 + 2
	for i = 0, self.extra_lives_ - 1 do put_badge(out, "ui/extra_badge", left + i * 20, 126) end
	put_text(out, 72, 164, self.ask_yes_ and c.kYellow or c.kIceWhite, "YES")
	put_text(out, 136, 164, self.ask_yes_ and c.kIceWhite or c.kYellow, "NO")
	put_badge(out, "ui/life_badge", self.ask_yes_ and 52 or 116, 160)
end

return M
