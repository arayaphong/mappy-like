-- D105: the name, the round map, single rounds and the saved progress (docs/world-map-plan.md).
package.path = "defold/?.lua;" .. package.path
local Session = require "mappy.app.map_session"
local Progress = require "mappy.app.progress"
local fixtures = require "test.fixtures"
local Pause = require "mappy.app.pause_menu"
local controls = require "mappy.core.control_events"
local draw = require "mappy.core.draw_commands"
local dt = require("mappy.core.constants").kSimStepSec

local function event(move, door)
	local e = controls.step_events()
	e.p1_input.move_x, e.p1_door_pressed, e.p1_input.action_door = move or 0, door or false, door or false
	return e
end

local function step(s, n, move)
	for _ = 1, n or 1 do s:step(dt, event(move)) end
end
local function push(s) s:step(dt, event(0, true)) end

local function texts(s)
	local list, found = draw.frame_draw_list(), {}
	s:collect_draw_commands(list)
	for _, layer in ipairs { "bg_texts", "fg_texts" } do
		for _, cmd in ipairs(list[layer]) do found[cmd.text] = true end
	end
	return found, list
end

local function images(s, name)
	local _, list = texts(s)
	local count = 0
	for _, layer in ipairs { "bg_images", "hud_images", "sprites" } do
		for _, cmd in ipairs(list[layer]) do if cmd.image == name then count = count + 1 end end
	end
	return count
end

-- The badges in the panel of the map. Those on the rounds stand higher.
local function map_lives(s)
	local _, list = texts(s)
	local count = 0
	for _, cmd in ipairs(list.bg_images) do
		if cmd.image == "map/badge" and cmd.rel_y * 288 > 260 then count = count + 1 end
	end
	return count
end

local function dt_steps(sec) return math.ceil(sec / dt) end

local function new(saved)
	math.randomseed(2)
	local s = { count = 0 }
	s.game = Session.new(saved, function(data) s.data, s.count = data, s.count + 1 end)
	assert(s.game:init("assets"))
	return s.game, s
end

local function player(cleared, name) return { version = 1, name = name or "ZED", cleared = cleared } end

local function on_map(cleared)
	local s, saves = new(player(cleared))
	push(s)
	assert(s:mode_name() == "world_map")
	step(s, 25)
	return s, saves
end

local function start_round(s)
	step(s, 25)
	push(s)
	for _ = 1, 400 do
		if s:in_play_mode() then return s:play_scene() end
		step(s)
	end
	error("the round did not start")
end

local seen_ending = false
local function until_map(s, limit)
	for _ = 1, limit or 3000 do
		if s:mode_name() == "world_map" then return end
		seen_ending = seen_ending or s:mode_name() == "ending"
		step(s)
	end
	error("no way back to the map")
end

local function until_phase(s, phase)
	for _ = 1, 3000 do
		if s:in_play_mode() and s:play_scene():phase_name() == phase then return end
		step(s)
	end
	error("did not reach " .. phase)
end

local function pass_round(s)
	until_phase(s, "active_play")
	s:play_scene():begin_round_clear()
	until_map(s)
end

local function check_progress()
	for _, bad in ipairs { 5, "x", {}, { version = 2, name = "ZED", cleared = 4 }, { version = 1, cleared = 4 },
			{ version = 1, name = "ZEDD", cleared = 4 }, { version = 1, name = "zed", cleared = 4 },
			{ version = 1, name = 7, cleared = 4 } } do
		local p = Progress.new(bad)
		assert(p:name() == nil and p:cleared() == 0 and p:last_open() == 1)
	end
	assert(Progress.new(nil):last_open() == 1)
	for cleared, want in pairs { [-3] = 0, [2.7] = 2, [99] = 16, [5] = 5 } do
		assert(Progress.new(player(cleared)):cleared() == want)
	end
	assert(Progress.new(player("many")):cleared() == 0 and Progress.new(player(0 / 0)):cleared() == 0)
	local p = Progress.new(player(15))
	p:pass(3)
	assert(p:cleared() == 15 and not p:all_cleared())
	p:pass(16)
	assert(p:all_cleared() and p:last_open() == 16)
	assert(Progress.new(p:data()):data().cleared == 16 and Progress.new(p:data()):name() == "ZED")
end

local function check_name()
	local s, saves = new()
	assert(not texts(s)["1UP   ROUND SCORE"] and not texts(s)["ROUND SCORE"], "no scores before the map")
	push(s)
	assert(s:mode_name() == "player_name" and saves.count == 0)
	local function pick(steps, way)
		for _ = 1, steps do step(s, 1, way) step(s, 1) end
		push(s)
	end
	pick(1, -1) pick(0) pick(0) -- "." is one to the left of A. The next box keeps the letter.
	assert(texts(s)["IS THIS YOUR NAME?"])
	step(s, 1, 1) push(s) -- NO starts over.
	assert(texts(s)["WHAT IS YOUR NAME?"])
	pick(0) pick(1, 1) pick(2, 1)
	step(s, 1)
	push(s)
	step(s, 60)
	assert(s:mode_name() == "world_map" and s:progress():name() == ".AC")
	assert(saves.count == 1 and saves.data.name == ".AC" and saves.data.cleared == 0)
	assert(texts(s)[".AC   ROUND SCORE"])
	-- Holding a direction waits, then runs.
	s = new()
	push(s)
	step(s, 20, 1)
	assert(texts(s)["B"] ~= nil)
	local function letter()
		local _, list = texts(s)
		for _, cmd in ipairs(list.bg_texts) do if cmd.scale == 2 then return cmd.text end end
	end
	assert(letter() == "B")
	step(s, 13, 1)
	assert(letter() == "E", letter())
	-- Up and down go a whole row of nine, around the ends, and run when held.
	local function lean(y, n, x)
		local ev = event(x or 0)
		ev.p1_input.move_y = y
		for _ = 1, n or 1 do s:step(dt, ev) end
		local now = letter()
		step(s)
		return now
	end
	step(s)
	assert(lean(1) == "N" and lean(1) == "W" and lean(1) == "E")
	assert(lean(-1) == "W" and lean(-1) == "N" and lean(-1) == "E")
	assert(lean(1, 21) == "W" and lean(1, 1, 1) == "X", "left and right win over up and down")
	for _ = 1, 3 do push(s) end
	assert(texts(s)["IS THIS YOUR NAME?"])
	lean(1) lean(-1)
	push(s)
	step(s, 60)
	assert(s:progress():name() == "XXX", "up and down leave YES and NO alone")
	-- The same player is not asked again.
	s = new(saves.data)
	push(s)
	assert(s:mode_name() == "world_map")
	-- Nobody there: back to the title.
	s = new()
	push(s)
	step(s, 3700)
	assert(s:in_attract_mode())
end

local function check_walk()
	local s = on_map(5) -- Rounds 1 to 6 are open. Mappy waits at 6, on a row that runs to the left.
	local map = s:map_scene()
	assert(map:round() == 6)
	step(s, 200, -1)
	assert(map:round() == 6 and not map:is_walking(), "a closed round is out of reach")
	step(s)
	step(s, 400, 1)
	assert(map:round() == 3 and not map:is_walking(), "held right leads back along the row and around its end")
	step(s)
	step(s, 400, 1)
	assert(map:round() == 4, "held right leads on around the end of the row, and does not turn back there")
	step(s)
	step(s, 1, -1) step(s, 100)
	assert(map:round() == 5, "one press walks one round")
	step(s, 1, 1) step(s, 100)
	step(s, 1, 1) step(s, 100)
	assert(map:round() == 3)
	step(s, 300, -1)
	assert(map:round() == 1)
	step(s, 100, -1)
	assert(map:round() == 1)
	-- The last round opens nothing after it.
	s = on_map(16)
	map = s:map_scene()
	assert(map:round() == 16 and texts(s)["CLEAR!"])
	step(s, 100, 1)
	assert(map:round() == 16)
	step(s, 300, -1)
	assert(map:round() == 15)
	-- Left alone, the title returns. The place on the map stays.
	step(s, 1900)
	assert(s:in_attract_mode())
	push(s)
	assert(s:mode_name() == "world_map" and s:map_scene():round() == 15)
end

local function check_rounds()
	-- A new player gets the story and the walk into the mansion.
	local s, saves = on_map(0)
	push(s)
	step(s, 45)
	assert(s:mode_name() == "story_intro")
	until_phase(s, "active_play")
	local hud = s:play_scene():world():hud()
	assert(hud.round_number == 1 and hud.reserve_lives == 2 and hud.score_1up == 0)
	hud.reserve_lives = 1
	s:play_scene():world():award_points(500)
	s:play_scene():begin_round_clear()
	until_map(s)
	assert(s:progress():cleared() == 1 and saves.count == 1 and saves.data.cleared == 1)
	-- Mappy walks on by himself, and a door held from the round does not start the next.
	push(s)
	assert(s:map_scene():round() == 1)
	step(s, 200)
	assert(s:map_scene():round() == 2 and s:mode_name() == "world_map")
	-- The lives and the score start again.
	local ps = start_round(s)
	assert(ps:phase_name() == "respawn_ready" and texts(s)["ROUND 2"])
	pass_round(s)
	assert(s:progress():cleared() == 2)
	step(s, 200)
	ps = start_round(s)
	assert(ps:in_bonus_round() and ps:bonus_scene():reserve_lives() == 2 and ps:bonus_scene():score_1up() == 0)
	until_map(s, 6000)
	assert(s:progress():cleared() == 3, "a bonus round is passed without a perfect game")
	-- A round played again changes nothing.
	step(s, 300)
	step(s, 300, 1)
	step(s, 300, -1)
	assert(s:map_scene():round() == 1)
	ps = start_round(s)
	assert(ps:phase_name() == "respawn_ready")
	pass_round(s)
	assert(s:progress():cleared() == 3 and s:map_scene():round() == 1 and not s:map_scene():is_walking())
	-- The last round ends the game.
	s = on_map(15)
	assert(s:map_scene():round() == 16)
	start_round(s)
	pass_round(s)
	assert(s:progress():all_cleared() and seen_ending)
	step(s, 300)
	assert(s:progress():all_cleared() and s:map_scene():round() == 16 and texts(s)["CLEAR!"])
end

local function check_leaving()
	local s, saves = on_map(4)
	local ps = start_round(s)
	until_phase(s, "active_play")
	assert(s:menu_kind() == "round" and s:can_end_game())
	local items = ps:world():items():remaining_count()
	ps:world():hud().reserve_lives = 0
	ps:world():award_points(900)
	s:end_current_game()
	assert(s:mode_name() == "world_map" and s:menu_kind() == "map")
	assert(s:progress():cleared() == 4 and s:map_scene():round() == 5)
	assert(saves.count == 1 and saves.data.best[5] == 900, "points count when the round is left")
	ps = start_round(s)
	until_phase(s, "active_play")
	local hud = ps:world():hud()
	assert(hud.reserve_lives == 2 and hud.score_1up == 0 and ps:world():items():remaining_count() == items)
	-- A lost life goes on in the same mansion. The last one leads back to the map.
	hud.reserve_lives = 1
	ps:world():award_points(300)
	ps:begin_caught()
	until_phase(s, "active_play")
	assert(ps:world():hud().reserve_lives == 0 and ps:world():hud().score_1up == 300)
	ps:begin_caught()
	until_phase(s, "game_over")
	assert(s:menu_kind() == nil)
	until_map(s)
	assert(s:progress():cleared() == 4 and s:map_scene():round() == 5)
	assert(start_round(s):world():hud().reserve_lives == 2)
end

local function top_line(s)
	local _, list = texts(s)
	local found = {}
	for _, layer in ipairs { "fg_texts" } do
		for _, cmd in ipairs(list[layer]) do
			if math.abs(cmd.rel_y - 1 / 36) < 1e-6 then found[#found + 1] = cmd.text end
		end
	end
	return found[1], found[2]
end

local function play_for(s, points, passed)
	start_round(s)
	until_phase(s, "active_play")
	s:play_scene():world():award_points(points)
	if passed then
		s:play_scene():begin_round_clear()
		until_map(s)
	else
		s:end_current_game()
	end
end

local function check_scores()
	local s, saves = on_map(4)
	assert(top_line(s) == "00" and select(2, top_line(s)) == "00")
	play_for(s, 5000)
	assert(saves.data.best[5] == 5000 and s:progress():total_score() == 5000)
	local total, best = top_line(s)
	assert(total == "5000" and best == "5000")
	-- Fewer points change nothing, and nothing is added up.
	play_for(s, 4000)
	assert(saves.data.best[5] == 5000 and s:progress():total_score() == 5000)
	-- In the round: the total, which waits for the end of the round, and the points made in it.
	start_round(s)
	until_phase(s, "active_play")
	total, best = top_line(s)
	assert(total == "5000" and best == "00")
	s:play_scene():world():award_points(6500)
	total, best = top_line(s)
	assert(total == "5000" and best == "6500")
	s:end_current_game()
	total, best = top_line(s)
	assert(total == "6500" and best == "6500")
	assert(s:progress():total_score() == 6500)
	-- Another round has its own.
	step(s, 25)
	step(s, 1, 1) step(s, 100)
	assert(s:map_scene():round() == 4)
	total, best = top_line(s)
	assert(total == "6500" and best == "00")
	play_for(s, 100)
	assert(s:progress():best_score(4) == 100 and s:progress():total_score() == 6600)
	-- They are there again when the game is opened the next time.
	assert(new(saves.data):progress():total_score() == 6600)
	-- An older save without scores and damaged scores start at 0.
	for _, best_list in ipairs { false, 7, { "x", -5, 0 / 0 } } do
		local data = player(4)
		data.best = best_list or nil
		assert(Progress.new(data):total_score() == 0 and Progress.new(data):cleared() == 4)
	end
	s:reset_player()
	assert(s:progress():total_score() == 0 and Progress.new(saves.data):total_score() == 0)
end

-- The first round ever with its story, and a bonus round.
local function check_other_top_lines()
	local s = new(player(0))
	push(s)
	step(s, 25) push(s) step(s, 60)
	local total, points = top_line(s)
	assert(s:mode_name() == "story_intro" and total == "00" and points == "00")
	local data = player(2)
	data.best = { 3000, 4000 }
	s = new(data)
	push(s)
	start_round(s):bonus_scene():award_points(480)
	total, points = top_line(s)
	assert(total == "7000" and points == "480")
end

local function check_lives()
	for total, lives in pairs { [0] = 2, [19990] = 2, [20000] = 3, [49990] = 3, [50000] = 4, [99990] = 4,
			[100000] = 5, [900000] = 5 } do
		local data = player(3)
		data.best = { total }
		assert(Progress.new(data):start_lives() == lives, total)
	end
	-- No life while playing, one on the map when the total gets there.
	local s = on_map(4)
	start_round(s)
	until_phase(s, "active_play")
	local hud = s:play_scene():world():hud()
	hud.reserve_lives = 1
	for _ = 1, 8 do s:play_scene():world():award_points(3000) end
	assert(hud.score_1up == 24000 and hud.reserve_lives == 1)
	s:play_scene():begin_round_clear()
	until_map(s)
	assert(map_lives(s) == 3 and texts(s)["1 MORE LIFE!"])
	local sounds = {}
	s:drain_sfx(sounds)
	local heard = {}
	for i, name in ipairs(sounds) do heard[name] = i end
	assert(heard.sfx_extra_life > heard.stop_all, "the sound follows the silence")
	step(s, dt_steps(5))
	assert(texts(s)["PUSH DOOR TO PLAY"])
	-- The next round starts with all of them.
	play_for(s, 10)
	assert(map_lives(s) == 3 and not texts(s)["1 MORE LIFE!"])
	-- The bonus round gives none either.
	s = on_map(2)
	start_round(s)
	assert(s:play_scene():in_bonus_round() and s:play_scene():bonus_scene():bonus_lives_given() == 2)
	until_map(s, 6000)
	assert(map_lives(s) == 2)
	-- The next start of the program begins with all of them.
	local data = player(3)
	data.best = { 30000, 30000 }
	s = new(data)
	push(s)
	assert(map_lives(s) == 4)
end

-- Plays the bonus round Mappy stands at with every balloon burst, or all but one.
local function play_bonus(s, perfect, on_card)
	local bs = start_round(s):bonus_scene()
	for _ = 1, 6000 do
		if s:mode_name() == "world_map" then return end
		if bs:phase_name() == "bonus_end_pause" then fixtures.set_pop_count(bs, perfect and 16 or 15, true) end
		step(s)
		if on_card and bs.tally_awarded_ and s:in_play_mode() then on_card() on_card = nil end
	end
	error("the bonus round did not end")
end

local function check_skills()
	-- Earned once for each bonus round, and saved in the step that gives it.
	local s, saves = on_map(2)
	play_bonus(s, false, function() assert(not texts(s)["POWER BURST"] and images(s, "ui/skills") == 0) end)
	assert(s:progress():skill_count() == 0 and not s:progress():is_perfect(3) and s:progress():cleared() == 3)
	s, saves = on_map(2)
	play_bonus(s, true, function()
		assert(texts(s)["POWER BURST"] and texts(s)["BLASTS CATS WHEN CORNERED"] and images(s, "ui/skills") == 1 and saves.count == 1 and saves.data.perfect[1] == 3)
		assert(saves.data.cleared == 2, "won before the round is over")
		local sounds, heard = {}, false
		s:drain_sfx(sounds)
		for _, name in ipairs(sounds) do heard = heard or name == "sfx_coin" end
		assert(heard)
	end)
	assert(s:progress():skill_count() == 1 and s:progress():is_perfect(3) and map_lives(s) == 2)
	step(s, 300)
	assert(s:map_scene():round() == 4 and images(s, "map/skills") == 1 and images(s, "map/star") == 1)
	step(s, 300, 1)
	assert(s:map_scene():round() == 3)
	play_bonus(s, true, function() assert(not texts(s)["POWER BURST"] and images(s, "ui/skills") == 0) end)
	assert(s:progress():skill_count() == 1)

	-- A skill is no life: the last one lost is GAME OVER, and the skills stay. They take the corner
	-- of the round flags.
	local data = player(8)
	data.perfect = { 3, 7 }
	s, saves = new(data)
	push(s) step(s, 25)
	local ps = start_round(s)
	until_phase(s, "active_play")
	assert(images(s, "ui/skills") == 2 and images(s, "ui/life_badge") == 2)
	assert(images(s, "ui/round_rose") + images(s, "ui/round_five") + images(s, "ui/round_ten") == 0)
	ps:world():skills():use("burst")
	ps:world():skills():step(3)
	assert(images(s, "ui/skills") == 3, "the colour rises over the grey one")
	ps:world():hud().reserve_lives = 0
	ps:begin_caught()
	until_phase(s, "game_over")
	until_map(s)
	assert(s:progress():skill_count() == 2 and images(s, "map/skills") == 2 and images(s, "map/star") == 2)
	assert(new(saves.data or data):progress():skill_count() == 2)

	-- Any order of the rounds gives the same skills; the fourth makes the other three work twice.
	data = player(14)
	data.perfect = { 11, 7 }
	s = new(data)
	push(s) step(s, 25)
	assert(images(s, "map/skills") == 2)
	assert(start_round(s):bonus_scene().perfect_gives_ == "clover")
	data = player(16)
	data.perfect = { 15, 7, 3, 11 }
	s = new(data)
	push(s) step(s, 25)
	assert(images(s, "map/skills") == 4 and images(s, "map/star") == 4)
	start_round(s)
	until_phase(s, "active_play")
	assert(images(s, "ui/skills_small") == 3 and images(s, "ui/charges") == 6 and images(s, "ui/skills") == 0)

	-- Damaged data cannot make skills out of nothing.
	data = player(5)
	data.perfect = { 3, 3, 4, 7, "x", 0 / 0 }
	local p = Progress.new(data)
	assert(p:skill_count() == 1 and p:is_perfect(3) and not p:is_perfect(7))
	data.perfect = nil
	assert(Progress.new(data):skill_count() == 0)
	s:reset_player()
	assert(s:progress():skill_count() == 0 and not s:progress():is_perfect(3))
end

local function check_menu()
	local press = { up_pressed = false, down_pressed = false, confirm_pressed = true, cancel_pressed = false }
	local down = { up_pressed = false, down_pressed = true, confirm_pressed = false, cancel_pressed = false }
	for kind, want in pairs { round = Pause.Action.EndGame, map = Pause.Action.Reset } do
		local menu = Pause.PauseMenu.new()
		menu:open(kind)
		menu:handle_input(down)
		local asked = menu:selected()
		assert(menu:handle_input(press) == Pause.Action.None and menu:selected() == Pause.Item.No)
		assert(menu:handle_input(press) == Pause.Action.None and menu:selected() == asked and menu:is_open())
		menu:handle_input(press)
		menu:handle_input(down)
		assert(menu:handle_input(press) == want and not menu:is_open())
	end
	local s, saves = on_map(9)
	s:reset_player()
	assert(s:mode_name() == "player_name" and saves.data.name == nil and saves.data.cleared == 0)
	assert(new(saves.data):progress():name() == nil)
end

local function check_ending()
	-- The round is saved before the ending, which shows the cast, then the makers, then the map.
	local s, saves = on_map(15)
	local ps = start_round(s)
	until_phase(s, "active_play")
	assert(texts(s)["ZED   ROUND SCORE"] or texts(s)["ROUND SCORE"])
	ps:world():award_points(20000)
	ps:begin_round_clear()
	for _ = 1, 3000 do
		if s:mode_name() == "ending" then break end
		step(s)
	end
	assert(s:mode_name() == "ending" and saves.data.cleared == 16 and s:menu_kind() == nil)
	push(s)
	assert(s:mode_name() == "ending", "a door from before the end skips nothing")
	local cast, makers = false, false
	for _ = 1, 3000 do
		if s:mode_name() ~= "ending" then break end
		local found = texts(s)
		assert(not found["CREDIT \226\136\158"] and not found["ROUND SCORE"] and not found["ZED   ROUND SCORE"])
		cast = cast or found["BOSS THE BIG BIT"] and found["NAUGHTY FOLKS"]
		if found["\194\169 1983 NAMCO"] then
			assert(cast, "the makers come after the cast")
			makers = found["NAMCO PRESENTS."]
		end
		step(s)
	end
	assert(cast and makers and s:mode_name() == "world_map" and s:map_scene():round() == 16)
	-- The lives the total has just brought are told of on the map.
	assert(map_lives(s) == 3 and texts(s)["1 MORE LIFE!"])
	-- The door skips it, and another round has no ending.
	start_round(s)
	until_phase(s, "active_play")
	s:play_scene():begin_round_clear()
	for _ = 1, 3000 do
		if s:mode_name() == "ending" then break end
		step(s)
	end
	step(s, 40)
	push(s)
	assert(s:mode_name() == "world_map")
	seen_ending = false
	s = on_map(5)
	start_round(s)
	pass_round(s)
	assert(not seen_ending)
end

-- The pictures of the bottom line do not lie on each other, and the round is the one played.
local function check_bottom_line(s, round, lives)
	local found, list = texts(s)
	assert(not found["PLAYER 1  READY!"] and not found["PLAYER 1"])
	local worth, right, left = 0, 0, 224
	local kWorth = { ["ui/round_rose"] = 1, ["ui/round_five"] = 5, ["ui/round_ten"] = 10 }
	for _, cmd in ipairs(list.hud_images) do
		local x = cmd.rel_x * 224
		if cmd.image == "ui/life_badge" then
			right = math.max(right, x + 16)
		elseif kWorth[cmd.image] then
			worth = worth + kWorth[cmd.image]
		else
			left = math.min(left, x)
		end
	end
	assert(worth == 0, "the skills have the corner of the round flags")
	assert(right == lives * 16 and right <= left)
end

-- A new player goes from the name to the end, one round after another.
local function check_whole_game()
	local s, saves = new()
	push(s)
	for _ = 1, 4 do step(s, 10) push(s) end
	until_map(s)
	local ready, over = false, false
	for round = 1, 16 do
		step(s, 200)
		local progress = s:progress()
		assert(s:map_scene():round() == round and progress:cleared() == round - 1 and progress:last_open() == round)
		-- The way on is shut: walking tries each direction.
		step(s, 60, round % 8 < 4 and 1 or -1)
		assert(s:map_scene():round() <= round)
		step(s, 1)
		while s:map_scene():round() < round or s:map_scene():is_walking() do step(s, 1, round % 8 < 4 and 1 or -1) end
		local lives = progress:start_lives()
		if round % 4 ~= 3 then
			-- Lose all lives first: the same round again, with all lives and no points.
			local ps = start_round(s)
			until_phase(s, "active_play")
			check_bottom_line(s, round, lives)
			ps:begin_caught()
			until_phase(s, "respawn_ready")
			step(s, 5)
			ready = ready or texts(s)["AAA READY!"]
			until_phase(s, "active_play")
			ps:world():hud().reserve_lives = 0
			ps:begin_caught()
			until_phase(s, "game_over")
			step(s, 5)
			local found = texts(s)
			over = over or found.AAA and found["GAME OVER"]
			until_map(s)
			assert(s:map_scene():round() == round and progress:cleared() == round - 1)
			ps = start_round(s)
			until_phase(s, "active_play")
			local hud = ps:world():hud()
			assert(hud.score_1up == 0 and hud.reserve_lives == lives and hud.round_number == round)
			ps:world():award_points(7000)
			ps:begin_round_clear()
		else
			start_round(s)
		end
		for _ = 1, 6000 do
			if not s:in_play_mode() then break end
			-- Up to the last picture the number stays, also on the card of the bonus round.
			check_bottom_line(s, round, lives)
			step(s)
		end
		assert(s:mode_name() == (round == 16 and "ending" or "world_map"))
		assert(progress:cleared() == round and saves.data.cleared == round)
	end
	assert(ready and over)
	until_map(s)
	-- 12 rounds of 7000, and what the bonus rounds give when nobody steers.
	assert(s:progress():all_cleared() and s:progress():total_score() >= 84000 and s:progress():start_lives() >= 4)
end

local function check_attract()
	local s = new(player(3))
	local seen, sounds = {}, {}
	for _ = 1, 40000 do
		if s:is_attract_cycle_finished() then break end
		step(s)
		seen[s.attract_:current_scene_name()] = true
		assert(not texts(s)["CREDIT \226\136\158"])
		-- The title and the cast are silent: no tune of a scene that is not open yet (D117).
		s:drain_sfx(sounds)
		local scene = s.attract_:current_scene_name()
		if scene == "title" or scene == "starring" then assert(#sounds == 0, sounds[1]) end
		for i = #sounds, 1, -1 do sounds[i] = nil end
	end
	assert(s:is_attract_cycle_finished() and seen.title and seen["demo-play"] and not seen.top5)
end

check_progress()
check_name()
check_walk()
check_rounds()
check_leaving()
check_menu()
check_scores()
check_other_top_lines()
check_lives()
check_skills()
check_ending()
check_whole_game()
check_attract()
print("ok: name, round map, single rounds, best scores, starting lives, skills, saved progress, menu, ending and all sixteen rounds")
