-- Exercise the real four-scene probe with a deterministic clock. Only the
-- accounting and draw counts are meaningful here, never the elapsed times.
local project, hz = arg[1], tonumber(arg[2])
package.path = project .. "/?.lua;" .. package.path
dofile("tests/defold_engine_stubs.lua")
local ticks, exited = 0, false
socket = { gettime = function() ticks = ticks + 1 return ticks / 1000000 end }
function sys.get_config_int(key, default)
	if key == "mappy.profile_hz" then return hz end
	if key == "mappy.profile_exit" then return 1 end
	return default
end
function sys.exit(code)
	assert(code == 0)
	exited = true
end

-- The bundle appends renderer.lua to the script that defines game.
game = require "main.game_loop"
if arg[3] == "missing-actor" then
	require("main.renderer.actors").draw_gosenzo = nil
end
dofile("tools/defold/profile/renderer.lua")
local state = {}
game.setup(state)
game.start(state, "assets")
for _ = 1, 4 * 14 * hz do update(state, 1 / hz) end
assert(exited, "renderer probe did not report four scenes")
