-- D116: the demo of the game with the round map shows that game: its ROUND card, its score and the
-- three skills. The demo of the original order stays as it was.
package.path = (arg[1] or ".") .. "/defold/?.lua;" .. package.path
local GameSession = require "mappy.app.game_session"
local MapSession = require "mappy.app.map_session"
local Skills = require "mappy.world.skills"
local events = require "mappy.core.control_events"
local draws = require "mappy.core.draw_commands"
local dt = require("mappy.core.constants").kSimStepSec
local idle, start = events.step_events(), events.step_events()
start.start1_pressed = true

local function step(s, ev)
	s:step(dt, ev or idle)
	s:drain_sfx(nil)
	local rumble = {}
	s:drain_rumble(rumble)
	assert(#rumble == 0, "a demo never shakes the phone")
end
local function open_demo(Session, ...)
	local s = Session.new(...)
	assert(s:init("assets", false, 2))
	s:seek_scene("demo-play")
	return s, assert(s:demo_scene())
end
local function look(s)
	local out = draws.frame_draw_list()
	s:collect_draw_commands(out)
	local seen = { text = {}, image = {} }
	for _, t in ipairs(out.fg_texts) do seen.text[t.text] = (seen.text[t.text] or 0) + 1 end
	for _, list in ipairs { out.sprites, out.hud_images } do
		for _, c in ipairs(list) do seen.image[c.image] = (seen.image[c.image] or 0) + 1 end
	end
	return seen
end
local blinks = {}
local function check_bars(s, score)
	local seen = look(s)
	-- DEMO blinks where the name of a player does.
	local named = seen.text["DEMO  ROUND SCORE"]
	blinks[named and "on" or "off"] = true
	assert((named or seen.text["ROUND SCORE"]) == 1 and seen.text[score == 0 and "00" or tostring(score)] == 1)
	assert(not seen.image["ui/game_over"] and not seen.image["ui/round_rose"] and not seen.image["ui/life_badge"])
	assert(seen.image["ui/skills"] >= 3 and not seen.text["CREDIT \226\136\158"] and not seen.text["12340"])
	return seen
end

local saves = 0
local saved = { version = 1, name = "ZED", cleared = 6, best = { 12340 }, perfect = { 3 } }
local s, demo = open_demo(MapSession, saved, function() saves = saves + 1 end)
local used, uses, use = {}, 0, Skills.use
function Skills:use(name)
	used[name], uses = true, uses + 1
	return use(self, name)
end
local passed, died, top = 0, 0, 0
for visit = 1, 12 do
	local round = demo:world():hud().round_number
	assert(check_bars(s, 0).text["ROUND " .. round] == 1)
	for _ = 1, 61 do step(s) end
	assert(check_bars(s, 0).text["ROUND " .. round] == 1)
	for _ = 1, 136 do step(s) check_bars(s, 0) end
	assert(demo:phase_name() == "active_play" and demo:world():mappy():wx() <= 411)
	for name in pairs(Skills.kNames) do
		assert(demo:world():skills():is_ready(name) == (name ~= "double"), "each demo starts with the three")
	end
	local last, score, n = nil, 0, 0
	while not s:is_attract_cycle_finished() do
		step(s)
		n = n + 1
		assert(n < 30000)
		if n % 40 == 0 then
			score = demo:current_hud().score_1up
			check_bars(s, score)
		end
		last = demo:phase_name()
	end
	if last == "round_clear" then passed = passed + 1 else died = died + 1 end
	top = math.max(top, score)
	assert(demo:world():hud().reserve_lives == 0)
	s:seek_scene("demo-play")
end
assert(passed > 0 and died > 0 and top > 3000 and used.burst and used.clover and blinks.on and blinks.off)

-- Nothing of it reaches the player.
assert(saves == 0 and s:progress():total_score() == 12340 and s:progress():skill_count() == 1)
step(s, start)
assert(s:mode_name() == "world_map")
local seen = look(s)
assert(not seen.text["DEMO  ROUND SCORE"])

-- Points give no life here either, and a second look changes nothing.
s, demo = open_demo(MapSession)
for _ = 1, 300 do step(s) end
demo:world():queue_sfx("sfx_item")
demo:world():hud().score_1up = 19990
require("mappy.core.hud").add_score(demo:world():hud(), 100)
assert(demo:world():hud().reserve_lives == 0)
local one, two = look(s), look(s)
for image, count in pairs(one.image) do assert(two.image[image] == count) end

-- The original order: the sign, the round flags, no points and no skills.
s, demo = open_demo(GameSession)
for _ = 1, 400 do step(s) end
seen = look(s)
assert(seen.image["ui/game_over"] == 1 and not seen.image["ui/skills"] and not demo:world():skills())
assert(not demo:world():hud().score_enabled and demo:world():hud().score_1up == 0)
-- The cat hit by the door in the lesson lies still, and its stars keep turning (D117).
s = MapSession.new()
assert(s:init("assets", false, 2))
s:seek_scene("howto")
local lying, before = 0, nil
for _ = 1, 700 do
	step(s)
	local out = draws.frame_draw_list()
	s:collect_draw_commands(out)
	for _, c in ipairs(out.sprites) do
		if c.meowky_act and c.daze_sec and c.motion_held then
			assert(not c.daze_still and (not before or math.abs(c.daze_sec - before - dt) < 1e-6))
			lying, before = lying + 1, c.daze_sec
		end
	end
end
assert(lying > 200)
print(("ok: D116 demo of the round-map game, %d passed, %d caught, skills used %d times, best score %d"):format(passed, died, uses, top))
