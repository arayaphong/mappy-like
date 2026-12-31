-- The map of the sixteen rounds. Mappy walks the road between the rounds that are open
-- and enters the one he stands at (defold/divergences.yaml, D105).

local constants = require "mappy.core.constants"
local dc = require "mappy.core.draw_commands"
local event_queue = require "mappy.core.event_queue"
local hud_lib = require "mappy.core.hud"
local numeric = require "mappy.support.numeric"
local round_difficulty = require "mappy.world.round_difficulty"

local kSimStepSec, kTimeEpsilon = constants.kSimStepSec, constants.kTimeEpsilon
local kRefW, kRefH = constants.kRefW, constants.kRefH
local c = constants.colors
local abs, floor, min = math.abs, math.floor, math.min
local idiv = numeric.idiv
local is_bonus_round = round_difficulty.is_bonus_round

local kRounds = 16
local kWalkPxPerSec = 2.0 / kSimStepSec
-- Look at the lit house first, then walk on to the round that has just opened.
local kOpenDelaySec = 40.0 * kSimStepSec
-- Left alone this long, the map goes back to the title.
local kIdleLimitSec = 30.0
-- A door still being pushed when the round ends must not start the next one.
local kQuietSec = 20.0 * kSimStepSec
-- How long the panel tells of a new life, and how fast it blinks.
local kNewsSec, kNewsBlinkSec = 4.0, 0.25
local kLeaveSec = 40.0 * kSimStepSec
local kDotSpacingPx = 5.0
local kDark, kWhite = dc.rgb(0x5B, 0x23, 0x18), dc.rgb(0xFF, 0xFF, 0xFF)

-- Middle of each round's mark.
local kStops = {
	{ 32, 234 }, { 96, 234 }, { 160, 234 },
	{ 184, 194 }, { 134, 194 }, { 82, 194 }, { 32, 194 },
	{ 32, 154 }, { 82, 154 }, { 134, 154 }, { 184, 154 },
	{ 184, 114 }, { 134, 114 }, { 82, 114 }, { 32, 114 },
	{ 112, 75 },
}
local kTrees = {
	{ 59, 229 }, { 128, 229 }, { 196, 222 }, { 108, 189 }, { 159, 189 }, { 57, 149 },
	{ 108, 109 }, { 57, 109 },
}
local kStars = {
	{ 12, 48 }, { 27, 63 }, { 40, 22 }, { 48, 56 }, { 72, 26 }, { 66, 70 }, { 71, 52 }, { 20, 78 }, { 52, 82 },
	{ 148, 40 }, { 157, 62 }, { 166, 36 }, { 172, 55 }, { 178, 74 }, { 184, 60 }, { 207, 66 }, { 214, 49 }, { 203, 80 },
}

-- The road climbs at the edge of the picture after rounds 3, 7, 11 and 15.
local kTurnX = { [3] = 209, [7] = 9, [11] = 209, [15] = 9 }

-- Points of the road from round i to the next, and its length.
local kLegs = {}
for i = 1, kRounds - 1 do
	local a, b, turn = kStops[i], kStops[i + 1], kTurnX[i]
	local points = turn and { a, { turn, a[2] }, { turn, b[2] }, b } or { a, b }
	local length = 0
	for k = 2, #points do
		length = length + abs(points[k][1] - points[k - 1][1]) + abs(points[k][2] - points[k - 1][2])
	end
	kLegs[i] = { points = points, turn = turn, length = length }
end

-- Position on a leg, and the direction walked there (0 while climbing).
local function point_on(leg, dist)
	local points = leg.points
	for k = 2, #points do
		local a, b = points[k - 1], points[k]
		local dx, dy = b[1] - a[1], b[2] - a[2]
		local length = abs(dx) + abs(dy)
		if dist <= length or k == #points then
			local part = min(1, dist / length)
			return a[1] + dx * part, a[2] + dy * part, dx == 0 and 0 or (dx > 0 and 1 or -1)
		end
		dist = dist - length
	end
end

local kDots = {}
for i, leg in ipairs(kLegs) do
	kDots[i] = {}
	for d = kDotSpacingPx, leg.length - 1, kDotSpacingPx do
		local x, y = point_on(leg, d)
		kDots[i][#kDots[i] + 1] = { x, y }
	end
end

-- The way to press for the next round: rows run right, left, right, left.
local function forward_way(round)
	return idiv(round, 4) % 2 == 0 and 1 or -1
end

local WorldMapScene = {}
WorldMapScene.__index = WorldMapScene

function WorldMapScene.new(progress)
	local self = setmetatable({ progress_ = progress, clock_sec_ = 0.0 }, WorldMapScene)
	self:enter(1, 2)
	return self
end

function WorldMapScene:name() return "world-map" end
function WorldMapScene:round() return self.at_ end
function WorldMapScene:is_walking() return self.leg_ ~= nil end

-- Mappy stands at round. When the round after it has just opened, he walks on by himself.
-- lives_won: lives the total score has just brought.
function WorldMapScene:enter(round, reserve_lives, just_passed, lives_won)
	self.at_ = numeric.clamp(round, 1, self.progress_:last_open())
	self.reserve_lives_ = reserve_lives
	self.lives_won_, self.news_sec_ = lives_won or 0, kNewsSec
	self.shown_open_ = self.progress_:last_open()
	self.opening_sec_ = nil
	if just_passed and self.at_ < self.shown_open_ then
		self.shown_open_ = self.at_
		self.opening_sec_ = kOpenDelaySec
	end
	self.leg_, self.leg_dist_, self.leg_step_ = nil, 0.0, 0
	self.facing_right_ = forward_way(self.at_) > 0
	self.walked_px_ = 0.0
	self.held_move_, self.idle_sec_ = 0, 0.0
	self.leave_sec_, self.quiet_sec_ = nil, kQuietSec
	self.pending_sfx_ = self.lives_won_ > 0 and { "sfx_extra_life" } or {}
end

function WorldMapScene:is_leaving() return self.leave_sec_ ~= nil and self.leave_sec_ <= kTimeEpsilon end
function WorldMapScene:has_waited_too_long() return self.idle_sec_ + kTimeEpsilon >= kIdleLimitSec end

local function start_walk(self, step)
	self.leg_ = step > 0 and self.at_ or self.at_ - 1
	self.leg_step_ = step
	self.leg_dist_ = step > 0 and 0.0 or kLegs[self.leg_].length
	self.walked_px_, self.prev_walked_px_ = 0.0, 0.0
	self.x_ = kStops[self.at_][1]
	self.prev_x_ = self.x_
end

local function arrive(self)
	self.at_ = self.leg_step_ > 0 and self.leg_ + 1 or self.leg_
	self.leg_ = nil
	if self.at_ > self.shown_open_ then
		self.shown_open_ = self.at_
		self.pending_sfx_[#self.pending_sfx_ + 1] = "sfx_item"
	end
end

local function walk(self, dt_sec)
	local leg = kLegs[self.leg_]
	local move = min(kWalkPxPerSec * dt_sec, self.leg_step_ > 0 and leg.length - self.leg_dist_ or self.leg_dist_)
	self.leg_dist_ = self.leg_dist_ + self.leg_step_ * move
	self.prev_walked_px_, self.walked_px_ = self.walked_px_, self.walked_px_ + move
	local x, _, way = point_on(leg, self.leg_dist_)
	self.prev_x_, self.x_ = self.x_, x
	if way ~= 0 then self.facing_right_ = way * self.leg_step_ > 0 end
	if self.leg_dist_ <= kTimeEpsilon or self.leg_dist_ + kTimeEpsilon >= leg.length then arrive(self) end
end

-- The step to the next round (1) or the one before (-1) for a pressed direction, or nil.
local function wanted_step(self, move_x)
	if move_x == 0 then return nil end
	local step = move_x == forward_way(self.at_) and 1 or -1
	local round = self.at_ + step
	return round >= 1 and round <= self.shown_open_ and step or nil
end

function WorldMapScene:advance(dt_sec, move_x, confirm)
	self.clock_sec_ = self.clock_sec_ + dt_sec
	if self.news_sec_ > 0 then self.news_sec_ = self.news_sec_ - dt_sec end
	if self.leave_sec_ then
		self.leave_sec_ = self.leave_sec_ - dt_sec
		return
	end
	if self.quiet_sec_ > 0 then
		self.quiet_sec_ = self.quiet_sec_ - dt_sec
		confirm = false
	end
	if self.opening_sec_ then
		self.opening_sec_ = self.opening_sec_ - dt_sec
		if confirm then
			-- In a hurry: the road is open and Mappy is there.
			self.opening_sec_ = nil
			self.leg_, self.leg_step_ = self.leg_ or self.at_, 1
			arrive(self)
		elseif self.leg_ then
			walk(self, dt_sec)
			if not self.leg_ then self.opening_sec_ = nil end
		elseif self.opening_sec_ <= kTimeEpsilon then
			start_walk(self, 1)
		end
		self.held_move_ = move_x
		return
	end
	if move_x ~= 0 or confirm then self.idle_sec_ = 0.0 else self.idle_sec_ = self.idle_sec_ + dt_sec end
	if self.leg_ then
		walk(self, dt_sec)
		if self.leg_ then return end
		-- Keep walking while the same direction leads on. At a turn it would lead back.
		if wanted_step(self, move_x) == self.leg_step_ then
			start_walk(self, self.leg_step_)
		else
			self.held_move_ = move_x
		end
		return
	end
	if confirm then
		self.leave_sec_ = kLeaveSec
		self.pending_sfx_[#self.pending_sfx_ + 1] = "sfx_coin"
		return
	end
	local step = move_x ~= self.held_move_ and wanted_step(self, move_x)
	self.held_move_ = move_x
	if step then
		start_walk(self, step)
		walk(self, dt_sec)
	end
end

---------------------------------------------------------------------------------------------------
-- The picture

local function put(out, layer, image, x, y, cell, cell_w)
	local cmd = dc.image_cmd(out)
	cmd.image, cmd.frame_index, cmd.frame_w = image, cell or 0, cell_w or 0
	cmd.rel_x, cmd.rel_y = x / kRefW, y / kRefH
	layer[#layer + 1] = cmd
	return cmd
end

-- The first dist pixels of a leg, in the colours of the mansion floors.
local function put_road(out, leg, dist)
	local bg, points = out.bg_images, leg.points
	local walked = 0
	for k = 2, #points do
		local a, b = points[k - 1], points[k]
		local length = abs(b[1] - a[1]) + abs(b[2] - a[2])
		local from = k > 2 and 4 or 0 -- A corner covers the first and last 4 pixels.
		local to = min(dist - walked, k < #points and length - 4 or length)
		if to > from then
			if a[2] == b[2] then
				local x0 = b[1] > a[1] and a[1] + from or a[1] - to
				put(out, bg, "map/road", x0, a[2] - 4, 0, 8).rel_w = (to - from) / kRefW
			else
				put(out, bg, "map/road", a[1] - 4, a[2] - to, 1, 8).rel_h = (to - from) / kRefH
			end
		end
		walked = walked + length
		if k < #points and dist >= walked then
			local corner = put(out, bg, "map/road", b[1] - 4, b[2] - 4, 2, 8)
			corner.flip_h, corner.flip_v = leg.turn < kRefW / 2, k == 2
		end
		if dist <= walked then return end
	end
end

-- The badge of an extra life, also on the bonus round that gave one.
local function put_gold(out, x, y)
	local cmd = put(out, out.bg_images, "ui/extra_badge", x, y)
	cmd.rel_w, cmd.rel_h = 12 / kRefW, 12 / kRefH
end

local function put_building(self, out, round)
	local x, y = kStops[round][1], kStops[round][2]
	local state = round > self.shown_open_ and 0 or round > self.progress_:cleared() and 1 or 2
	if round == kRounds then
		put(out, out.bg_images, "map/castle", x - 33, y - 56, state, 66)
	elseif is_bonus_round(round) then
		put(out, out.bg_images, "map/balloons", x - 14, y - 34, min(state, 1), 32)
	else
		local cmd = put(out, out.bg_images, "map/houses", x - 18, y - 37, round_difficulty.normal_round_ordinal(round) - 1, 36)
		cmd.src_y, cmd.src_h = state * 32, 32
	end
	if state == 2 then
		local badge_x = round == kRounds and x + 34 or is_bonus_round(round) and x - 22 or x + 8
		if self.progress_:is_perfect(round) then
			put_gold(out, badge_x, y - 18)
		else
			put(out, out.bg_images, "map/badge", badge_x, y - 18)
		end
	end
end

local function put_mark(self, out, round)
	local x, y = kStops[round][1], kStops[round][2]
	if round > self.shown_open_ then
		put(out, out.bg_images, "map/marks", x - 11, y - 6, 0, 22)
		return
	end
	local here = round == self.at_ and not self.leg_
	local wide = round >= 10
	put(out, out.bg_images, "map/marks", x - 11, y - 6, (wide and 3 or 1) + (here and 1 or 0), 22)
	out.bg_texts[#out.bg_texts + 1] = dc.text_cmd(tostring(round), (x - (wide and 8 or 4)) / kRefW, (y - 4) / kRefH,
		here and kWhite or kDark)
end

local function actor(out, sheet, x, y, motion_sec)
	local cmd = dc.image_cmd(out)
	cmd.image, cmd.frame_w = sheet, 16
	cmd.rel_x, cmd.rel_y, cmd.motion_sec = x / kRefW, y / kRefH, motion_sec
	out.sprites[#out.sprites + 1] = cmd
	return cmd
end

-- Meowky keeps watch on a row until Mappy reaches it.
local function put_cat(self, out, row_y, start)
	local span = 152
	local walked = (start + self.clock_sec_ * constants.kMeowkyWalkSpeedPxPerSec) % (2 * span)
	local right = walked < span
	local x = 28 + (right and walked or 2 * span - walked) - 4
	local cmd = actor(out, "sprites/meowky", x, row_y - 21, self.clock_sec_)
	cmd.meowky_act, cmd.meowky_right, cmd.walk_x = 1, right, x
end

local function put_mappy(self, out)
	local x, y = kStops[self.at_][1], kStops[self.at_][2]
	if not self.leg_ then
		local cmd = actor(out, "sprites/mappy", x - 8, y - 21, self.clock_sec_)
		cmd.mappy_act, cmd.flip_h = 1, self.facing_right_
		return
	end
	x, y = point_on(kLegs[self.leg_], self.leg_dist_)
	-- The boots follow the distance walked, so they do not slide on the road.
	local cmd = actor(out, "sprites/mappy", x - 8, y - 21, self.walked_px_ / constants.kMappyWalkSpeedPxPerSec)
	cmd.mappy_act, cmd.flip_h = 2, self.facing_right_
	cmd.walk_x, cmd.walk_prev_x = x - 8, self.prev_x_ - 8
	cmd.walk_prev_sec = self.prev_walked_px_ / constants.kMappyWalkSpeedPxPerSec
end

local function put_text(out, x, y, color, text)
	out.bg_texts[#out.bg_texts + 1] = dc.text_cmd(text, x / kRefW, y / kRefH, color)
end

local kMansionNames = { [0] = "MANSION A", "MANSION B", "MANSION C", "MANSION D" }

local function put_panel(self, out)
	put(out, out.bg_images, "map/panel", 0, 251)
	local round = self.at_
	local place = round == kRounds and "GORO CASTLE" or kMansionNames[idiv(round, 4)]
	if is_bonus_round(round) then
		place = "BONUS STAGE"
	end
	put_text(out, 14, 259, c.kYellow, "ROUND " .. round)
	put_text(out, 82, 259, c.kCyan, place)
	for i = 0, self.progress_:extra_lives() - 1 do put_gold(out, 205 - 11 * i, 257) end
	if self.lives_won_ > 0 and self.news_sec_ > 0 then
		local bright = floor(self.news_sec_ / kNewsBlinkSec) % 2 == 0
		put_text(out, 14, 272, bright and c.kYellow or c.kRed, self.lives_won_ .. " MORE LIFE!")
	else
		put_text(out, 14, 272, c.kGreen, "PUSH DOOR TO PLAY")
	end
	for i = 0, numeric.clamp(self.reserve_lives_, 0, 5) - 1 do
		put(out, out.bg_images, "map/badge", 204 - 12 * i, 270)
	end
end

function WorldMapScene:collect_draw_commands(out)
	dc.clear(out)
	local hud = hud_lib.hud_state()
	-- All rounds together under the name, the best of this round beside it.
	hud.score_1up, hud.high_score = self.progress_:total_score(), self.progress_:best_score(self.at_)
	hud.show_credit_line = false
	hud_lib.emit_hud(out, hud)

	local bg = out.bg_images
	for i, star in ipairs(kStars) do put(out, bg, "map/road", star[1], star[2], i % 5 == 0 and 5 or 4, 8) end
	put(out, bg, "map/scenery", 188, 24, 0, 24)
	for i, dots in ipairs(kDots) do
		if i >= self.shown_open_ then
			for _, dot in ipairs(dots) do put(out, bg, "map/road", dot[1] - 4, dot[2] - 4, 3, 8) end
		end
	end
	for i, leg in ipairs(kLegs) do
		if i < self.shown_open_ then
			put_road(out, leg, leg.length)
		elseif self.leg_ == i then
			put_road(out, leg, self.leg_dist_)
		end
	end
	for _, tree in ipairs(kTrees) do
		local cmd = put(out, bg, "map/scenery", tree[1] - 6, tree[2] - 16, 2, 12)
		cmd.src_y, cmd.src_h = 8, 16
	end
	for round = kRounds, 1, -1 do
		put_building(self, out, round)
		put_mark(self, out, round)
	end
	if self.progress_:all_cleared() then
		put_text(out, 20, 28, c.kYellow, "ALL")
		put_text(out, 20, 40, c.kYellow, "CLEAR!")
	else
		local goro = actor(out, "sprites/goro", 104, 34, self.clock_sec_)
		goro.goro_act, goro.goro_right = 1, false
	end
	if self.shown_open_ < 12 then put_cat(self, out, 114, 40) end
	if self.shown_open_ < 8 then put_cat(self, out, 154, 190) end
	put_mappy(self, out)
	put_panel(self, out)
end

function WorldMapScene:drain_sfx(out) event_queue.drain(self.pending_sfx_, out) end

return WorldMapScene
