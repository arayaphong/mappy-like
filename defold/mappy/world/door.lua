-- the door beat clock, the chimney release timer
-- and the doors (normal wooden doors and flashing power doors).

local constants = require "mappy.core.constants"
local draw_commands = require "mappy.core.draw_commands"
local numeric = require "mappy.support.numeric"

local kSimStepSec, kTimeEpsilon, kRefW = constants.kSimStepSec, constants.kTimeEpsilon, constants.kRefW
local trunc, imod = numeric.trunc, numeric.imod
local abs, max, min = math.abs, math.max, math.min

local M = {}

-- Fields of a plain object copied into a fresh one of the same class (C++ copies these by value).
local function copy_object(obj)
	local c = {}
	for k, v in pairs(obj) do
		c[k] = v
	end
	return setmetatable(c, getmetatable(obj))
end
M.copy_object = copy_object

------------------------------------------------------------------------------------------------
-- DoorTimer: periodic beat (3 steps per swing/flash beat).
local DoorTimer = {}
DoorTimer.__index = DoorTimer
DoorTimer.kBeatIntervalSteps = 3
DoorTimer.kIdleCycleSteps = 8
M.DoorTimer = DoorTimer

function DoorTimer.new()
	local t = setmetatable({}, DoorTimer)
	t:reset()
	return t
end

DoorTimer.copy = copy_object

function DoorTimer:reset()
	self.steps_until_beat_ = DoorTimer.kBeatIntervalSteps
	self.running_ = false
	self.beats_ = 0
	self.phase_ = 0.0
	self.carry_sec_ = 0.0
	self.saved_steps_before_beat_ = -1
	self.beat_this_step_ = false
	self.beat_last_step_ = false
end

function DoorTimer:advance(dt_sec)
	self.carry_sec_ = self.carry_sec_ + dt_sec
	while self.carry_sec_ + kTimeEpsilon >= kSimStepSec do
		self.carry_sec_ = self.carry_sec_ - kSimStepSec
		self.steps_until_beat_ = self.steps_until_beat_ - 1
		self.beat_last_step_ = self.beat_this_step_
		self.beat_this_step_ = false
		self.saved_steps_before_beat_ = -1
		if self.running_ and self.steps_until_beat_ == 0 then
			self.saved_steps_before_beat_ = 0
			self.beat_this_step_ = true
			self.steps_until_beat_ = DoorTimer.kBeatIntervalSteps
			self.beats_ = self.beats_ + 1
		elseif self.steps_until_beat_ < 0 then
			self.steps_until_beat_ = self.steps_until_beat_ + DoorTimer.kIdleCycleSteps
		end
		self:update_phase()
	end
end

-- How far the picture is from the last beat to the next, 0 to below 1. Only for drawing. It stays
-- where it is while the clock is stopped, and never goes back between two beats.
function DoorTimer:update_phase()
	if self.beat_this_step_ then
		self.phase_ = 0.0
	elseif self.running_ then
		self.phase_ = max(self.phase_, 1.0 - self.steps_until_beat_ / DoorTimer.kBeatIntervalSteps)
	end
end

function DoorTimer:set_running(running)
	if not running and self.running_ and self.beat_this_step_ then
		self.steps_until_beat_ = self.saved_steps_before_beat_
		self.beat_this_step_ = false
		self.beats_ = self.beats_ - 1
		self.phase_ = 1.0 - 1.0 / DoorTimer.kBeatIntervalSteps
	end
	self.saved_steps_before_beat_ = -1
	self.running_ = running
end

function DoorTimer:start_with_this_step()
	self.running_ = true
	if self.steps_until_beat_ == 0 then
		self.saved_steps_before_beat_ = 0
		self.beat_this_step_ = true
		self.steps_until_beat_ = DoorTimer.kBeatIntervalSteps
		self.beats_ = self.beats_ + 1
		self.phase_ = 0.0
		return true
	end
	return false
end

function DoorTimer:running() return self.running_ end
function DoorTimer:beats() return self.beats_ end
function DoorTimer:phase() return self.phase_ end
function DoorTimer:beats_before_step() return self.beats_ - (self.beat_this_step_ and 1 or 0) end
function DoorTimer:beat_last_step() return self.beat_last_step_ end

------------------------------------------------------------------------------------------------
-- ChimneyTimer: cat releases from the roof chimney (32-step cooldown, 32-step window).
local ChimneyTimer = {}
ChimneyTimer.__index = ChimneyTimer
ChimneyTimer.kCooldownSteps = 32
ChimneyTimer.kReleaseWindowSteps = 32
M.ChimneyTimer = ChimneyTimer

function ChimneyTimer.new()
	local t = setmetatable({}, ChimneyTimer)
	t:reset()
	return t
end

ChimneyTimer.copy = copy_object

function ChimneyTimer:reset()
	self.cooldown_steps_ = 17
	self.window_steps_ = ChimneyTimer.kReleaseWindowSteps
	self.steps_ = 0
	self.carry_sec_ = 0.0
end

function ChimneyTimer:advance(dt_sec)
	self.carry_sec_ = self.carry_sec_ + dt_sec
	while self.carry_sec_ + kTimeEpsilon >= kSimStepSec do
		self.carry_sec_ = self.carry_sec_ - kSimStepSec
		if self.cooldown_steps_ > 0 then
			self.cooldown_steps_ = self.cooldown_steps_ - 1
			if self.cooldown_steps_ == 0 then
				self.window_steps_ = ChimneyTimer.kReleaseWindowSteps
			end
		else
			self.window_steps_ = self.window_steps_ - 1
			if self.window_steps_ <= 0 then
				self.cooldown_steps_ = ChimneyTimer.kCooldownSteps
				self.window_steps_ = ChimneyTimer.kReleaseWindowSteps
			end
		end
		self.steps_ = self.steps_ + 1
	end
end

function ChimneyTimer:restart_cooldown()
	self.cooldown_steps_ = 1
	self.window_steps_ = ChimneyTimer.kReleaseWindowSteps
end

function ChimneyTimer:steps() return self.steps_ end

function ChimneyTimer:try_take_release_beat()
	if self.cooldown_steps_ > 0 then
		return false
	end
	self.cooldown_steps_ = ChimneyTimer.kCooldownSteps
	self.window_steps_ = ChimneyTimer.kReleaseWindowSteps
	return true
end

------------------------------------------------------------------------------------------------
-- Door
local kPowerDoorColorCycle = { 1, 1, 2, 2, 3, 4, 4, 3 }
local kLeafColorCycleOffset = 6
local kMicrowaveSfxLagSec = 1.0 * kSimStepSec
local kDefaultDoorTimer = DoorTimer.new()

local function cycle_color(beats)
	return kPowerDoorColorCycle[imod(beats, 8) + 1]
end

local Door = {}
Door.__index = Door
M.Door = Door

function Door.new(wx, uy, is_power, opens_right, timer)
	return setmetatable({
		wx_ = wx,
		uy_ = uy,
		is_power_ = is_power,
		was_power_ = is_power,
		opens_right_ = opens_right,
		timer_ = timer or kDefaultDoorTimer,
		opening_ = false,
		open_sec_ = 0.0,
		microwave_fired_sec_ = 0.0,
		microwave_due_ = false,
		progress_ = 0.0,
		closing_ = false,
		fired_microwave_ = false,
		power_leaf_ = false,
		mappy_request_ = false,
		claim_steps_ = 0,
		cats_knocked_by_own_push_ = 0,
		last_mappy_press_ = false,
		press_beat_taken_ = false,
		progress_before_ = 0.0,
		moved_by_beat_ = false,
		closing_before_ = false,
		swing_seen_beats_ = 0,
		flashing_ = false,
		flash_start_beats_ = 0,
		closed_color_idx_ = 0,
		leaf_color_idx_ = 0,
		emitted_slam_ = false,
		emitted_microwave_ = false,
		emitted_microwave_sfx_ = false,
	}, Door)
end

-- A copy keeps pointing at the same timer, as the C++ copy keeps the pointer.
Door.copy = copy_object

function Door:enable_flashing(enabled)
	if enabled and not self.flashing_ then
		self.flashing_ = true
		self.flash_start_beats_ = self.timer_:beats()
	elseif not enabled then
		self.flashing_ = false
	end
end

function Door:set_closed_color_idx(idx) self.closed_color_idx_ = idx end

function Door:update_flash(dt_sec)
	if not self.is_power_ or not self.flashing_ or dt_sec <= 0.0 or self.timer_:beats() == self.flash_start_beats_ then
		return
	end
	self.closed_color_idx_ = cycle_color(self.timer_:beats())
end

function Door:show_beat_color()
	if self.is_power_ and self.flashing_ then
		self.closed_color_idx_ = cycle_color(self.timer_:beats())
	end
end

function Door:refresh_flash_color()
	if self.is_power_ and self.flashing_ and self.timer_:beats() ~= self.flash_start_beats_ then
		self.closed_color_idx_ = cycle_color(self.timer_:beats())
	end
end

function Door:is_closed() return not self.opening_ and not self.closing_ and self.progress_ <= 0.0 end
function Door:is_opening() return self.opening_ and self.progress_ < 3.0 end
function Door:is_closing() return self.closing_ end

function Door:swing_frame()
	local p = trunc(self.progress_ + 0.5)
	if self.closing_ then
		return p >= 3 and 3 or 6 - p
	end
	return p
end

function Door:mappy_sees_closing()
	return self.closing_ or (self.moved_by_beat_ and self.closing_before_)
end

function Door:mappy_swing_frame()
	local p0 = self.moved_by_beat_ and self.progress_before_ or self.progress_
	local p = trunc(p0 + 0.5)
	if self:mappy_sees_closing() then
		return p >= 3 and 3 or 6 - p
	end
	return p
end

-- Mappy moves before the doors, so he still meets the leaf as its last beat left it.
function Door:mappy_sees_moving()
	local swing = self:mappy_swing_frame()
	if swing == 0 then return self.opening_ end
	return swing ~= 3 or self.closing_
end

function Door:has_swung_shut() return self.closing_ and self.progress_ < 3.0 - 1e-6 end

function Door:takes_shut_step_now()
	return self.closing_ and self.progress_ >= 3.0 - 1e-6 and self.timer_:beats() > self.swing_seen_beats_
end

function Door:took_press_beat() return self.press_beat_taken_ end
function Door:is_open() return not self.closing_ and self.progress_ >= 3.0 end
function Door:mappy_request_pending() return self.mappy_request_ and (self:is_opening() or self.closing_) end
function Door:set_mappy_request() self.mappy_request_ = true end
-- When Mappy and a cat open a door together the original takes Mappy's press, since he moves
-- first. Our cats run one step ahead of him, so his press may also come a step later.
function Door:note_cat_opened()
	self.claim_steps_, self.cats_knocked_by_own_push_ = 2, 0
end
function Door:note_cat_knocked_itself() self.cats_knocked_by_own_push_ = self.cats_knocked_by_own_push_ + 1 end
-- The number of cats whose knock is Mappy's now, or nil when the door is not his to claim.
function Door:claim_from_cat()
	if self.claim_steps_ == 0 then return nil end
	self.claim_steps_ = 0
	self:set_mappy_request()
	return self.cats_knocked_by_own_push_
end
function Door:last_mappy_press() return self.last_mappy_press_ end
function Door:set_last_mappy_press(last) self.last_mappy_press_ = last end
function Door:is_power() return self.is_power_ end
function Door:power_spent() return self.fired_microwave_ or (self.was_power_ and not self.is_power_) end
-- The leaf of a Power Door from its first beat of opening until its first beat of closing. It never
-- throws a Mappy who stands still.
function Door:shows_power_leaf()
	local swing = self:mappy_swing_frame()
	return (self.is_power_ or (self.power_leaf_ and self.closing_)) and swing >= 1 and swing <= 3
end
-- The open leaf of a Power Door that has sent its wave, until the first beat of its closing.
function Door:shows_spent_leaf() return self.power_leaf_ and not self:has_swung_shut() end
-- Beats the leaf has taken towards shut, 0 to 2, as the cats see it: a beat of this very step has
-- not reached them yet.
function Door:shut_beats()
	local closing, p = self.closing_, self.progress_
	if self.moved_by_beat_ and self.timer_:beats() > self.timer_:beats_before_step() then
		closing, p = self.closing_before_, self.progress_before_
	end
	return closing and 3 - trunc(p + 0.5) or 0
end
-- The same for a leaf on its way open.
function Door:open_beats()
	if not self.opening_ then return 0 end
	local p = self.progress_
	if self.moved_by_beat_ and self.timer_:beats() > self.timer_:beats_before_step() then p = self.progress_before_ end
	return p < 3.0 and trunc(p + 0.5) or 0
end
function Door:opens_right() return self.opens_right_ end
function Door:wx() return self.wx_ end
function Door:uy() return self.uy_ end
function Door:hinge_wx() return self.opens_right_ and self.wx_ or (self.wx_ + 16.0) end
function Door:floor_uy() return self.uy_ + 8.0 end

function Door:open()
	if self.opening_ or self.closing_ or self.progress_ > 0.0 then
		return false
	end
	self.opening_ = true
	self.open_sec_ = 0.0
	self.microwave_due_ = false
	self.swing_seen_beats_ = self.timer_:beats_before_step()
	self.mappy_request_ = false
	return true
end

function Door:open_without_beam()
	if not self:open() then
		return false
	end
	self.emitted_microwave_ = true
	self.emitted_microwave_sfx_ = true
	return true
end

function Door:close()
	if not self:is_open() then
		return false
	end
	self.opening_ = false
	self.closing_ = true
	self.swing_seen_beats_ = self.timer_:beats_before_step()
	self.mappy_request_ = false
	self.power_leaf_ = self.fired_microwave_ and self.is_power_
	if self.fired_microwave_ then
		self.is_power_ = false
	end
	return true
end

function Door:take_last_beat()
	if self.timer_:beat_last_step() and self.swing_seen_beats_ == self.timer_:beats() then
		self.swing_seen_beats_ = self.swing_seen_beats_ - 1
		self.press_beat_taken_ = true
	end
end

-- Callers that consume the result immediately can reuse their own event table.
function Door:update(dt_sec, events)
	local ev = events or {}
	ev.slammed, ev.fire_microwave, ev.microwave_sfx = false, false, false
	if dt_sec <= 0.0 then
		return ev
	end
	if self.claim_steps_ > 0 then self.claim_steps_ = self.claim_steps_ - 1 end
	local press_beat = self.press_beat_taken_
	self.press_beat_taken_ = false
	self.progress_before_ = self.progress_
	self.closing_before_ = self.closing_
	self.moved_by_beat_ = false
	local new_beats = self.timer_:beats() - self.swing_seen_beats_
	self.swing_seen_beats_ = self.timer_:beats()
	self.moved_by_beat_ = new_beats > 0 and not press_beat
	if self.closing_ then
		self.progress_ = max(0.0, self.progress_ - new_beats)
		if self.progress_ <= kTimeEpsilon then
			self.progress_ = 0.0
			self.closing_ = false
			self.open_sec_ = 0.0
			self.emitted_slam_ = false
			if self.is_power_ then
				self.emitted_microwave_ = false
				self.emitted_microwave_sfx_ = false
			end
		end
		return ev
	end
	if not self.opening_ then
		return ev
	end
	self.open_sec_ = self.open_sec_ + dt_sec
	self.progress_ = min(3.0, self.progress_ + new_beats)
	if new_beats > 0 then
		self.leaf_color_idx_ = imod(self.timer_:beats() + kLeafColorCycleOffset, 8)
	end
	if not self.is_power_ and not self.emitted_slam_ and self.progress_ >= 1.0 then
		self.emitted_slam_ = true
		ev.slammed = true
	end
	local fully_open_before = self.microwave_due_
	self.microwave_due_ = self.progress_ >= 3.0 - kTimeEpsilon
	if self.is_power_ and not self.emitted_microwave_ and fully_open_before then
		self.emitted_microwave_ = true
		self.fired_microwave_ = true
		ev.fire_microwave = true
		self.microwave_fired_sec_ = self.open_sec_
	end
	if self.is_power_ and self.emitted_microwave_ and not self.emitted_microwave_sfx_
		and self.open_sec_ + kTimeEpsilon >= self.microwave_fired_sec_ + kMicrowaveSfxLagSec then
		self.emitted_microwave_sfx_ = true
		ev.microwave_sfx = true
	end
	return ev
end

function Door:is_near_actor(actor_wx, actor_uy)
	local floor_uy = self.uy_ + 8.0
	return abs(actor_uy - floor_uy) < 6.0 and abs(actor_wx - self.wx_) <= 24.0
end

-- The swing as drawn: between two beats the leaf grows or shrinks towards the next picture and
-- reaches its width just as the beat shows that picture. The game itself only knows progress_.
function Door:drawn_swing()
	if self.closing_ then
		return max(0.0, self.progress_ - self.timer_:phase())
	elseif self:is_opening() then
		return min(3.0, self.progress_ + self.timer_:phase())
	end
	return self.progress_
end

-- Called before the shared timer advances to the next simulation step.
function Door:remember_swing()
	self.previous_swing_ = self:drawn_swing()
end

function Door:emit_draw(out, cam)
	local sx = cam:world_to_screen_x(self.wx_)
	if sx + 24.0 <= 0.0 or sx >= kRefW then
		return
	end
	local cmd = draw_commands.door_cmd()
	cmd.rel_x = sx / kRefW
	cmd.rel_y = cam.to_rel_y(self.uy_)
	cmd.progress = self.progress_
	cmd.is_power = self.is_power_ or (self.power_leaf_ and self.closing_ and self.progress_ >= 3.0 - kTimeEpsilon)
	cmd.opens_right = self.opens_right_
	cmd.closed_color_idx = self.closed_color_idx_
	cmd.leaf_color_idx = self.leaf_color_idx_
	cmd.swing = self:drawn_swing()
	if self.previous_swing_ ~= cmd.swing then
		cmd.previous_swing = self.previous_swing_
		-- A spent power door switches to its ordinary leaf at the first closing beat.
		cmd.power_leaf = self.closing_ and self.power_leaf_
	end
	-- A power door's leaf comes out in the color of its first picture.
	cmd.swing_color_idx = self.leaf_color_idx_
	if self:is_opening() and self.progress_ < 1.0 then
		cmd.swing_color_idx = imod(self.timer_:beats() + 1 + kLeafColorCycleOffset, 8)
	end
	out.bg_doors[#out.bg_doors + 1] = cmd
end

return M
