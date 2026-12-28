-- Android, web browsers and Linux gamepads share the events of core/rumble_events.lua.

local rumble = require "mappy.core.rumble_events"

local M = {}

-- The events of one step. Of several, the strongest counts, per simulation step.
function M.play(events, gamepad)
	local best = events[1]
	if best == nil or (not gamepad and not vibrate and not html5) then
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
	elseif vibrate then
		vibrate.start(spec.duration_ms)
	elseif html5.run then
		-- The browser can deny vibration even when the API exists.
		pcall(html5.run, string.format(
			"typeof navigator.vibrate === 'function' && !document.hidden && navigator.vibrate(%d)",
			spec.duration_ms))
	end
end

return M
