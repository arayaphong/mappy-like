-- the horizontal follow camera for the 480-px mansion seen
-- through the 224-px picture. scroll_px stays at target_wx - 104 within [1, max_scroll_px].

local constants = require "mappy.core.constants"
local numeric = require "mappy.support.numeric"

local kRefW, kRefH = constants.kRefW, constants.kRefH
local clamp = numeric.clamp
local max, min, ceil = math.max, math.min, math.ceil

local Camera = {}
Camera.__index = Camera

Camera.kFollowColumnPx = 104.0
Camera.kSpriteMinScrollPx = 2.0
Camera.kPlayerMinScrollPx = -1.0
-- Positions build up from fractional steps: a stop counts once the target is within this of it.
Camera.kStopEpsPx = 1e-6

local kFollowColumnPx = Camera.kFollowColumnPx
local kSpriteMinScrollPx = Camera.kSpriteMinScrollPx
local kPlayerMinScrollPx = Camera.kPlayerMinScrollPx
local kStopEpsPx = Camera.kStopEpsPx

function Camera.new(max_scroll_px)
	return setmetatable({
		max_scroll_px_ = max_scroll_px or 232.0,
		scroll_px_ = 1.0,
		player_scroll_px_ = 1.0,
		player_column_shift_px_ = 0.0,
		target_wx_ = 0.0,
		has_target_ = false,
		locked_ = false,
	}, Camera)
end

-- Camera is a value member in the C++ classes: copy where they copy.
function Camera:copy()
	local c = {}
	for k, v in pairs(self) do -- plain fields only; order does not matter for a copy
		c[k] = v
	end
	return setmetatable(c, Camera)
end

function Camera:reset(max_scroll_px)
	self.max_scroll_px_ = max_scroll_px or 232.0
	self.scroll_px_ = 1.0
	self.player_scroll_px_ = 1.0
	self.has_target_ = false
	self.locked_ = false
	self.player_column_shift_px_ = 0.0
end

function Camera:lock_at(scroll_px)
	self.locked_ = true
	self.scroll_px_ = clamp(scroll_px, 1.0, self.max_scroll_px_)
	self.player_scroll_px_ = self.scroll_px_
	self.has_target_ = false
	self.player_column_shift_px_ = 0.0
end

function Camera:lock_unclamped(scroll_px)
	self.locked_ = true
	self.scroll_px_ = scroll_px
	self.player_scroll_px_ = self.scroll_px_
	self.has_target_ = false
	self.player_column_shift_px_ = 0.0
end

function Camera:unlock()
	self.locked_ = false
end

function Camera:set_scroll(scroll_px)
	self.scroll_px_ = clamp(scroll_px, 1.0, self.max_scroll_px_)
	self.player_scroll_px_ = self.scroll_px_
	self.has_target_ = false
	self.player_column_shift_px_ = 0.0
end

-- Wave movement needs the next scroll before the camera actually follows.
function Camera:scroll_if_following(target_wx)
	if self.locked_ then return self.scroll_px_ end
	local max_scroll = self.max_scroll_px_
	local left_stop_wx = kFollowColumnPx + 1.0
	local right_stop_wx = max_scroll + kFollowColumnPx
	if not self.has_target_ then
		return clamp(target_wx - kFollowColumnPx, 1.0, max_scroll)
	elseif target_wx < self.target_wx_ then
		if target_wx <= left_stop_wx - 1.0 + kStopEpsPx then
			return 1.0
		elseif target_wx < right_stop_wx - kStopEpsPx then
			return max(1.0, self.scroll_px_ + (target_wx - self.target_wx_))
		end
	elseif target_wx > self.target_wx_ then
		if target_wx + kStopEpsPx >= right_stop_wx then
			return max_scroll
		elseif target_wx > left_stop_wx - 1.0 + kStopEpsPx then
			return min(max_scroll, self.scroll_px_ + (target_wx - self.target_wx_))
		end
	end
	return self.scroll_px_
end

-- Follow rules (stops, the player's own column).
function Camera:follow(target_wx)
	if self.locked_ then
		return
	end
	local max_scroll = self.max_scroll_px_
	local at_right_stop = self.has_target_ and self.scroll_px_ >= max_scroll
	local was_left_stop = self.has_target_ and self.scroll_px_ <= 1.0
	self.scroll_px_ = self:scroll_if_following(target_wx)
	local left_right_stop = at_right_stop and self.scroll_px_ < max_scroll
	local player_left_wx = kFollowColumnPx + kPlayerMinScrollPx
	local left_player_stop = self.has_target_ and self.target_wx_ < player_left_wx - kStopEpsPx
		and target_wx > player_left_wx + kStopEpsPx
	local prev_target_wx = self.target_wx_
	self.target_wx_ = target_wx
	self.has_target_ = true
	if left_player_stop then
		self.player_column_shift_px_ = player_left_wx - prev_target_wx
	elseif (self.scroll_px_ <= 1.0 and was_left_stop) or self.scroll_px_ >= max_scroll then
		self.player_column_shift_px_ = 0.0
	elseif left_right_stop then
		self.player_column_shift_px_ = self.scroll_px_ - (target_wx - kFollowColumnPx)
	end
	self.player_scroll_px_ = clamp(target_wx - kFollowColumnPx + self.player_column_shift_px_,
		kPlayerMinScrollPx, max_scroll)
end

-- Only for a copy that draws one picture.
function Camera:shift(px)
	self.scroll_px_, self.player_scroll_px_ = self.scroll_px_ + px, self.player_scroll_px_ + px
end

function Camera:scroll_px() return self.scroll_px_ end
function Camera:snapped_scroll_px() return ceil(self.scroll_px_ - kStopEpsPx) end
function Camera:scroll_rel_x() return self:snapped_scroll_px() / kRefW end

function Camera:world_to_screen_x(wx) return wx - self:snapped_scroll_px() end

-- Sprites: when the follow runs into the far left, the playfield stops a pixel before the
-- sprites do; a camera held in place moves both together.
function Camera:sprite_to_screen_x(wx)
	local s = self:snapped_scroll_px()
	return wx - (self.locked_ and s or max(s, kSpriteMinScrollPx))
end

-- The followed player holds its fixed screen column a little past where the playfield stops.
function Camera:player_to_screen_x(wx)
	if self.has_target_ and wx == self.target_wx_ then
		return wx - self.player_scroll_px_
	end
	return wx - self:snapped_scroll_px()
end

function Camera:forget_target() self.has_target_ = false end
function Camera:to_rel_x(wx) return (wx - self:snapped_scroll_px()) / kRefW end
-- Static in C++; callable as Camera.to_rel_y(uy) or camera:to_rel_y(uy).
function Camera.to_rel_y(a, b)
	return (b or a) / kRefH
end

return Camera
