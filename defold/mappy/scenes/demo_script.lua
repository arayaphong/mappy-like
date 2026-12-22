-- Port of reimpl/src/scenes/demo_script.hpp / demo_script.cpp: the attract demo's lever and
-- button script, and its player. Each step holds the lever (or presses the button once) a time.

local constants = require "mappy.core.constants"
local files = require "mappy.support.files"
local control_events = require "mappy.core.control_events"

local kSimStepSec, kTimeEpsilon = constants.kSimStepSec, constants.kTimeEpsilon
local max = math.max

local M = {}

local DemoScript = {}
DemoScript.__index = DemoScript
M.DemoScript = DemoScript

function DemoScript.new()
	return setmetatable({ steps_ = {} }, DemoScript)
end

-- Returns true, or false and the error text.
function DemoScript:load(inputs_tsv)
	local f = files.open(inputs_tsv, "rb")
	if not f then
		return false, "Failed to open demo play script: " .. inputs_tsv
	end
	local data = f:read("*a")
	f:close()
	self.steps_ = {}
	for line in (data .. "\n"):gmatch("([^\n]*)\n") do
		if line ~= "" and line:sub(1, 1) ~= "#" then
			local tag, dur, mx, door = line:match("^%s*(%S+)%s+(%S+)%s+(%S+)%s+(%S+)")
			local dur_sec, move_x, action_door = tonumber(dur), tonumber(mx), tonumber(door)
			if tag ~= "STEP" or not dur_sec or not move_x or not action_door then
				return false, "Malformed line in " .. inputs_tsv .. ": " .. line
			end
			self.steps_[#self.steps_ + 1] = { dur_sec = dur_sec, move_x = move_x, action_door = action_door ~= 0 }
		end
	end
	-- the last data line may be the file's end without a newline: the pattern above added one
	if #self.steps_ == 0 then
		return false, "No STEP entries loaded from " .. inputs_tsv
	end
	return true
end

function DemoScript:steps() return self.steps_ end

local DemoScriptPlayer = {}
DemoScriptPlayer.__index = DemoScriptPlayer
M.DemoScriptPlayer = DemoScriptPlayer

function DemoScriptPlayer.new()
	return setmetatable({ script_ = nil, idx_ = 0, step_sec_ = 0.0, pressed_idx_ = -1 }, DemoScriptPlayer)
end

function DemoScriptPlayer:start(script)
	self.script_ = script
	self.idx_ = 0
	self.step_sec_ = 0.0
	self.pressed_idx_ = -1
end

local function input(move_x, door)
	local p = control_events.player_input()
	p.move_x = move_x
	p.action_door = door
	return p
end

function DemoScriptPlayer:current()
	local steps = self.script_ and self.script_.steps_
	if steps == nil or self.idx_ >= #steps then
		return input(0, false)
	end
	local ahead = self.idx_
	local ahead_sec = self.step_sec_ + kSimStepSec
	while ahead < #steps and ahead_sec + kTimeEpsilon >= steps[ahead + 1].dur_sec do
		ahead_sec = ahead_sec - steps[ahead + 1].dur_sec
		ahead = ahead + 1
	end
	local door_pulse = false
	if ahead < #steps and steps[ahead + 1].action_door and self.pressed_idx_ ~= ahead then
		self.pressed_idx_ = ahead
		door_pulse = true
	end
	return input(steps[self.idx_ + 1].move_x, door_pulse)
end

function DemoScriptPlayer:advance(dt_sec)
	if self.script_ == nil then
		return
	end
	local steps = self.script_.steps_
	self.step_sec_ = self.step_sec_ + dt_sec
	while self.idx_ < #steps and self.step_sec_ + kTimeEpsilon >= steps[self.idx_ + 1].dur_sec do
		self.step_sec_ = max(0.0, self.step_sec_ - steps[self.idx_ + 1].dur_sec)
		self.idx_ = self.idx_ + 1
	end
end

function DemoScriptPlayer:time_to_next_change()
	if self.script_ == nil or self.idx_ >= #self.script_.steps_ then
		return 1e9
	end
	return max(0.0, self.script_.steps_[self.idx_ + 1].dur_sec - self.step_sec_)
end

return M
