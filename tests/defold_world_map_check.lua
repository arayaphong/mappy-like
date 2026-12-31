-- D105: the name, the round map, single rounds and the saved progress (docs/world-map-plan.md).
package.path = "defold/?.lua;" .. package.path
local Session = require "mappy.app.map_session"
local Progress = require "mappy.app.progress"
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

local function until_map(s, limit)
	for _ = 1, limit or 3000 do
		if s:mode_name() == "world_map" then return end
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
	assert(not texts(s)["1UP   HIGH SCORE"] and not texts(s)["HIGH SCORE"], "no scores before the map")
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
	assert(texts(s)[".AC   HIGH SCORE"])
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
	-- The lives go on, the score starts again.
	local ps = start_round(s)
	assert(ps:phase_name() == "respawn_ready" and texts(s)["ROUND 2"])
	pass_round(s)
	assert(s:progress():cleared() == 2)
	step(s, 200)
	ps = start_round(s)
	assert(ps:in_bonus_round() and ps:bonus_scene():reserve_lives() == 1 and ps:bonus_scene():score_1up() == 0)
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
	-- In the round: its own points and its own best, which follows once it is beaten.
	start_round(s)
	until_phase(s, "active_play")
	total, best = top_line(s)
	assert(total == "00" and best == "5000")
	s:play_scene():world():award_points(6500)
	total, best = top_line(s)
	assert(total == "6500" and best == "6500")
	s:end_current_game()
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
	assert(s.lives_ == 2 and texts(s)["1 MORE LIFE!"])
	local sounds = {}
	s:drain_sfx(sounds)
	local heard = {}
	for i, name in ipairs(sounds) do heard[name] = i end
	assert(heard.sfx_extra_life > heard.stop_all, "the sound follows the silence")
	step(s, dt_steps(5))
	assert(texts(s)["PUSH DOOR TO PLAY"])
	-- Leaving or losing gives the lives of a new game.
	play_for(s, 10)
	assert(s.lives_ == 3 and not texts(s)["1 MORE LIFE!"])
	-- The bonus round gives none either.
	s = on_map(2)
	start_round(s)
	assert(s:play_scene():in_bonus_round() and s:play_scene():bonus_scene():bonus_lives_given() == 2)
	until_map(s, 6000)
	assert(s.lives_ == 2)
	-- The next start of the program begins with all of them.
	local data = player(3)
	data.best = { 30000, 30000 }
	assert(new(data).lives_ == 4)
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

local function check_attract()
	local s = new(player(3))
	local seen = {}
	for _ = 1, 40000 do
		if s:is_attract_cycle_finished() then break end
		step(s)
		seen[s.attract_:current_scene_name()] = true
		s:drain_sfx(nil)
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
check_lives()
check_attract()
print("ok: name, round map, single rounds, best scores, starting lives, saved progress and menu")
