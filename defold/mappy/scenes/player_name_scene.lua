-- The first game asks for the player's name: three letters, then YES or NO.

local constants = require "mappy.core.constants"
local dc = require "mappy.core.draw_commands"
local event_queue = require "mappy.core.event_queue"
local hud_lib = require "mappy.core.hud"
local top5_lib = require "mappy.scenes.top5_scene"

local kSimStepSec, kTimeEpsilon = constants.kSimStepSec, constants.kTimeEpsilon
local kRefW, kRefH = constants.kRefW, constants.kRefH
local c = constants.colors
local floor = math.floor

local kLetters = "ABCDEFGHIJKLMNOPQRSTUVWXYZ."
local kNameLength = 3
local kLettersPerRow = 9
-- A held direction waits, then runs through the letters.
local kRepeatDelaySec = 20.0 * kSimStepSec
local kRepeatSec = 6.0 * kSimStepSec
local kEndSec = 48.0 * kSimStepSec
local kIdleLimitSec = 60.0
local kWhite, kGold = dc.rgb(255, 255, 255), dc.rgb(0xFF, 0xDF, 0x4A)

local PlayerNameScene = {}
PlayerNameScene.__index = PlayerNameScene

function PlayerNameScene.new()
	local self = setmetatable({}, PlayerNameScene)
	self:reset()
	self.pending_sfx_ = {} -- The tune waits until the scene opens.
	return self
end

function PlayerNameScene:name() return "player-name" end

function PlayerNameScene:reset()
	self.picked_ = {}
	self.letter_ = 1
	self.yes_ = true
	self.held_move_, self.repeat_sec_ = 0, 0.0
	self.clock_sec_, self.idle_sec_, self.end_sec_ = 0.0, 0.0, nil
	self.pending_sfx_ = { "loop:bgm_name_entry" }
end

function PlayerNameScene:player_name() return table.concat(self.picked_) end
function PlayerNameScene:is_asking() return #self.picked_ == kNameLength end
function PlayerNameScene:is_finished() return self.end_sec_ ~= nil and self.end_sec_ + kTimeEpsilon >= kEndSec end
function PlayerNameScene:has_waited_too_long() return self.idle_sec_ + kTimeEpsilon >= kIdleLimitSec end

local function sound(self, name) self.pending_sfx_[#self.pending_sfx_ + 1] = name end

-- way: -1, 1 along a row, or a whole row of letters up or down.
local function move(self, way)
	if self:is_asking() then
		-- YES and NO stand side by side.
		if math.abs(way) == 1 then self.yes_ = way < 0 end
	else
		self.letter_ = (self.letter_ - 1 + way) % #kLetters + 1
	end
end

local function confirm(self)
	if not self:is_asking() then
		self.picked_[#self.picked_ + 1] = kLetters:sub(self.letter_, self.letter_)
		self.yes_ = true
		sound(self, "sfx_item")
	elseif self.yes_ then
		self.end_sec_ = 0.0
		sound(self, "stop:bgm_name_entry")
		sound(self, "bgm_name_entry_end")
	else
		self.picked_ = {}
	end
end

function PlayerNameScene:advance(dt_sec, move_x, pressed, move_y)
	-- Left and right win over a second direction held with them.
	local way = move_x ~= 0 and move_x or (move_y or 0) * kLettersPerRow
	self.clock_sec_ = self.clock_sec_ + dt_sec
	if self.end_sec_ then
		self.end_sec_ = self.end_sec_ + dt_sec
		return
	end
	if way ~= 0 or pressed then self.idle_sec_ = 0.0 else self.idle_sec_ = self.idle_sec_ + dt_sec end
	if pressed then
		confirm(self)
		-- The next box starts with a fresh press.
		self.held_move_, self.repeat_sec_ = way, kRepeatDelaySec
		return
	end
	if way ~= self.held_move_ then
		self.held_move_, self.repeat_sec_ = way, kRepeatDelaySec
		if way ~= 0 then move(self, way) end
	elseif way ~= 0 then
		self.repeat_sec_ = self.repeat_sec_ - dt_sec
		if self.repeat_sec_ <= kTimeEpsilon then
			self.repeat_sec_ = self.repeat_sec_ + kRepeatSec
			move(self, way)
		end
	end
end

local function put(out, image, x, y, cell, cell_w)
	local cmd = dc.image_cmd(out)
	cmd.image, cmd.frame_index, cmd.frame_w = image, cell or 0, cell_w or 0
	cmd.rel_x, cmd.rel_y = x / kRefW, y / kRefH
	out.bg_images[#out.bg_images + 1] = cmd
end

local function put_text(out, x, y, color, text, scale)
	local cmd = dc.text_cmd(text, x / kRefW, y / kRefH, color)
	cmd.scale = scale
	out.bg_texts[#out.bg_texts + 1] = cmd
end

local function put_middle(out, y, color, text)
	put_text(out, 112 - #text * 4, y, color, text)
end

function PlayerNameScene:collect_draw_commands(out)
	dc.clear(out)
	top5_lib.emit_house(out, 0.0)
	local asking = self:is_asking()
	put_middle(out, 84, c.kCyan, asking and "IS THIS YOUR NAME?" or "WHAT IS YOUR NAME?")
	for i = 1, kNameLength do
		local current = i == #self.picked_ + 1
		local x = 112 + (i - 2) * 34
		put(out, "map/name-box", x - 18, 98, current and 1 or 0, 36)
		local letter = self.picked_[i] or current and kLetters:sub(self.letter_, self.letter_)
		if letter then put_text(out, x - 8, 112, (current or asking) and kGold or c.kCream, letter, 2) end
	end
	if asking then
		local x = self.yes_ and 60 or 120
		put(out, "map/badge", x - 15, 178)
		put_text(out, 60, 180, self.yes_ and kGold or c.kIceWhite, "YES")
		put_text(out, 120, 180, self.yes_ and c.kIceWhite or kGold, "NO")
	else
		for i = 1, #kLetters do
			local col, row = (i - 1) % kLettersPerRow, floor((i - 1) / kLettersPerRow)
			local x, y = 32 + col * 19, 164 + row * 18
			if i == self.letter_ then put(out, "map/letter", x - 4, y - 4) end
			put_text(out, x, y, i == self.letter_ and kWhite or c.kIceWhite, kLetters:sub(i, i))
		end
	end
	put_middle(out, 226, c.kYellow, asking and "LEFT RIGHT  CHOOSE" or "MOVE  CHOOSE")
	put_middle(out, 239, c.kGreen, "DOOR  OK")

	local goro = dc.image_cmd(out)
	goro.image, goro.frame_w, goro.goro_act, goro.motion_sec = "sprites/goro", 16, 1, self.clock_sec_
	goro.rel_x, goro.rel_y, goro.goro_right = 104 / kRefW, 48 / kRefH, false
	out.sprites[#out.sprites + 1] = goro
	local mappy = dc.image_cmd(out)
	mappy.image, mappy.frame_w, mappy.mappy_act, mappy.motion_sec = "sprites/mappy", 16, 1, self.clock_sec_
	mappy.rel_x, mappy.rel_y, mappy.flip_h = 16 / kRefW, 240 / kRefH, true
	out.sprites[#out.sprites + 1] = mappy
end

function PlayerNameScene:drain_sfx(out) event_queue.drain(self.pending_sfx_, out) end

return PlayerNameScene
