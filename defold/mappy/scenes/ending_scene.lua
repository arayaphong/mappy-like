-- The end of the game, after the sixteenth round: the cast and the makers, as the opening
-- introduces them (defold/divergences.yaml, D108). The door leads on to the map.
local constants = require "mappy.core.constants"
local event_queue = require "mappy.core.event_queue"
local StarringScene = require "mappy.scenes.starring_scene"
local kSimStepSec, kTimeEpsilon = constants.kSimStepSec, constants.kTimeEpsilon

-- A door still being pushed at the end of the round must not skip the ending.
local kQuietSec = 30.0 * kSimStepSec
local kMakersSec = 5.0

local EndingScene = {}
EndingScene.__index = EndingScene

function EndingScene.new()
	local self = setmetatable({ cast_ = StarringScene.new() }, EndingScene)
	self:reset()
	self.pending_sfx_ = {} -- The tune waits until the scene opens.
	return self
end

function EndingScene:name() return "ending" end
function EndingScene:is_finished() return self.finished_ end

function EndingScene:reset()
	self.cast_:begin_cast()
	self.quiet_sec_, self.makers_sec_, self.finished_ = kQuietSec, nil, false
	self.pending_sfx_ = { "loop:bgm_name_entry" }
end

function EndingScene:advance(dt_sec, confirm)
	if self.quiet_sec_ > 0 then
		self.quiet_sec_ = self.quiet_sec_ - dt_sec
	elseif confirm then
		self.finished_ = true
	end
	if self.makers_sec_ then
		self.makers_sec_ = self.makers_sec_ - dt_sec
		if self.makers_sec_ <= kTimeEpsilon then self.finished_ = true end
		return
	end
	self.cast_:advance(dt_sec)
	if self.cast_:is_cast_over() then
		self.cast_:show_makers()
		self.makers_sec_ = kMakersSec
	end
end

function EndingScene:collect_draw_commands(out) self.cast_:collect_draw_commands(out) end
function EndingScene:drain_sfx(out) event_queue.drain(self.pending_sfx_, out) end

return EndingScene
