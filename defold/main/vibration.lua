-- Makes the phone vibrate for the game's rumble events (core/rumble_events.lua): a jump on a
-- trampoline, a trampoline that tears, a door that knocks Mappy. Needs the native extension in
-- tools/defold/android-extension/, which only the Android app has; elsewhere nothing happens.

local rumble = require "mappy.core.rumble_events"

local M = {}

-- The events of one step. Of several, the strongest counts, as in reimpl/src/main.cpp.
function M.play(events)
	local best = events[1]
	if best == nil or vibrate == nil then
		return
	end
	for _, ev in ipairs(events) do
		if rumble.priority(ev) > rumble.priority(best) then
			best = ev
		end
	end
	vibrate.start(rumble.spec_for(best).duration_ms)
end

return M
