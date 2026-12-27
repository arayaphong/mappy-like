-- a trap floor of rounds 12-14.
-- State is one of "armed", "open", "closed" (the C++ state_name text).

local constants = require "mappy.core.constants"
local draw_commands = require "mappy.core.draw_commands"
local numeric = require "mappy.support.numeric"

local kRefW = constants.kRefW
local idiv, imod = numeric.idiv, numeric.imod
local abs = math.abs

local kOpenSteps = 180
local kBlinkColours = 8
local kBlinkStepsPerColour = 4
local kRedrawFrame = 8
local kHoleFrame = 10
local kPanelW = 8.0
local kBeamOffsetBelowFloor = 16.0

local TrapFloor = {}
TrapFloor.__index = TrapFloor

function TrapFloor.new(def)
	return setmetatable({
		state_ = "armed",
		column_ = def.column,
		floor_uy_ = def.uy,
		marks_ = 0,
		blink_steps_ = 0,
		open_steps_ = 0,
		fresh_open_ = false,
		blinking_ = false,
	}, TrapFloor)
end

function TrapFloor:copy()
	local c = {}
	for k, v in pairs(self) do
		c[k] = v
	end
	return setmetatable(c, TrapFloor)
end

function TrapFloor.foot_column(wx, dir, right_offset, left_offset)
	return math.floor((wx + (dir > 0 and right_offset or left_offset)) / kPanelW)
end

function TrapFloor:panel_mask(foot_col, floor_uy)
	if self.state_ ~= "armed" or abs(floor_uy - self.floor_uy_) > 0.5 then
		return 0
	end
	if foot_col == self.column_ + 1 then
		return 1
	end
	if foot_col == self.column_ then
		return 2
	end
	return 0
end

function TrapFloor:add_mark(b) self.marks_ = bit.bor(self.marks_, b) end
function TrapFloor:marks() return self.marks_ end
function TrapFloor:fully_marked() return self.marks_ == 3 end
function TrapFloor:clear_marks() self.marks_ = 0 end
function TrapFloor:redraw() self.blinking_ = false end
function TrapFloor:state() return self.state_ end
function TrapFloor:state_name() return self.state_ end
function TrapFloor:column() return self.column_ end
function TrapFloor:floor_uy() return self.floor_uy_ end
function TrapFloor:open_steps() return self.open_steps_ end

function TrapFloor:open()
	self.state_ = "open"
	self.marks_ = 0
	self.open_steps_ = kOpenSteps
	self.fresh_open_ = true
end

function TrapFloor:step()
	if self.state_ == "armed" then
		self.blink_steps_ = imod(self.blink_steps_ + 1, kBlinkColours * kBlinkStepsPerColour)
		self.blinking_ = true
	elseif self.state_ == "open" then
		if self.fresh_open_ then
			self.fresh_open_ = false
			return
		end
		self.open_steps_ = self.open_steps_ - 1
		if self.open_steps_ <= 0 then
			self.open_steps_ = 0
			self.state_ = "closed"
		end
	end
end

function TrapFloor:is_hole_at(foot_col, floor_uy)
	return self.state_ == "open" and abs(floor_uy - self.floor_uy_) <= 0.5
		and (foot_col == self.column_ or foot_col == self.column_ + 1)
end

function TrapFloor:emit_draw(out, cam)
	if self.state_ == "closed" then
		return
	end
	local frame
	if self.state_ == "open" then
		frame = kHoleFrame
	elseif self.blinking_ then
		frame = imod(idiv(self.blink_steps_, kBlinkStepsPerColour), kBlinkColours)
	else
		frame = kRedrawFrame
	end
	for i = 0, 1 do
		local sx = cam:world_to_screen_x((self.column_ + i) * kPanelW)
		if not (sx + kPanelW <= 0.0 or sx >= kRefW) then
			local cmd = draw_commands.image_cmd(out)
			cmd.image = "house/trap_floor"
			cmd.frame_index = frame
			cmd.frame_w = 8
			cmd.rel_x = sx / kRefW
			cmd.rel_y = cam.to_rel_y(self.floor_uy_ + kBeamOffsetBelowFloor)
			cmd.rel_w = kPanelW / kRefW
			out.bg_images[#out.bg_images + 1] = cmd
		end
	end
end

return TrapFloor
