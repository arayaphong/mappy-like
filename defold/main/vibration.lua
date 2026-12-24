-- The Android phone and Linux gamepad share the events of core/rumble_events.lua.

local rumble = require "mappy.core.rumble_events"

local M = {}

-- The events of one step. Of several, the strongest counts, as in reimpl/src/main.cpp.
function M.play(events, gamepad)
	local best = events[1]
	if best == nil or (not gamepad and not vibrate) then
		return
	end
	for _, ev in ipairs(events) do
		if rumble.priority(ev) > rumble.priority(best) then
			best = ev
		end
	end
	local spec = rumble.spec_for(best)
	if gamepad then
		gamepad:play(spec)
	else
		vibrate.start(spec.duration_ms)
	end
end

return M
