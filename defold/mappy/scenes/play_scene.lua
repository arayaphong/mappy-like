-- PlayScene owns the world, the phase clock and the input and sound queues.
-- Phase handlers consume part of the update and return the time left for the next phase.
local constants = require "mappy.core.constants"
local numeric = require "mappy.support.numeric"
local mansion_layout = require "mappy.world.mansion_layout"
local round_difficulty = require "mappy.world.round_difficulty"
local MansionWorld = require "mappy.world.mansion_world"
local DemoControls = require "mappy.scenes.demo_controls"
local DemoRounds = require "mappy.scenes.demo_rounds"
local Skills = require "mappy.world.skills"
local hud_lib = require "mappy.core.hud"
local BonusRoundScene = require "mappy.scenes.bonus_round_scene"
local timing = require "mappy.scenes.play.timing"
local entry = require "mappy.scenes.play.entry"
local active = require "mappy.scenes.play.active"
local death = require "mappy.scenes.play.death"
local rounds = require "mappy.scenes.play.rounds"
local view = require "mappy.scenes.play.view"

local kSimStepSec, kTimeEpsilon = constants.kSimStepSec, constants.kTimeEpsilon
local max, clamp = math.max, numeric.clamp
local is_bonus_round = round_difficulty.is_bonus_round
local kStoryBlinkLagSec = 10.0 * kSimStepSec
local kDemoDeathShockStep = 102
-- Each of the three, once before it rests.
local kDemoSkills = 3

local PlayScene = {}
PlayScene.__index = PlayScene

local steps = {
	demo_card = entry.step_demo_card,
	demo_entry = entry.step_demo_entry,
	first_round_entry = entry.step_first_round_entry,
	respawn_ready = entry.step_respawn_ready,
	respawn_pre_play = entry.step_respawn_pre_play,
	active_play = active.step_active_play,
	caught_and_death = death.step_caught_and_death,
	round_clear = rounds.step_round_clear,
	bonus_round = rounds.step_bonus_round,
	game_over = death.step_game_over,
}

-- Keep the single-phase methods available to callers that drive one phase directly.
for phase, step in pairs(steps) do
	PlayScene["step_" .. phase] = step
end
PlayScene.enter_active_play = active.enter_active_play
PlayScene.begin_caught = death.begin_caught
PlayScene.caught_step = death.caught_step
PlayScene.update_caught_pose = death.update_caught_pose
PlayScene.begin_round_clear = rounds.begin_round_clear
PlayScene.bonus_round_next = rounds.bonus_round_next
PlayScene.collect_draw_commands = view.collect_draw_commands
PlayScene.current_hud = view.current_hud

function PlayScene:change_phase(phase)
	-- Keep the origin through the READY card and the house setup that follows.
	if phase == "respawn_ready" then
		self.ready_from_ = self.phase_
	elseif phase ~= "respawn_pre_play" then
		self.ready_from_ = nil
	end
	self.phase_, self.phase_sec_ = phase, 0.0
	self.world_:end_skills()
end

-- Used for a fresh scene and for a restart on the same scene.
local function reset_play_state(self)
	-- END GAME can leave cues scheduled for a play step that never ran.
	self.delayed_sfx_ = {}
	self.play_elapsed_sec_ = 0.0
	self.scene_clock_sec_ = 0.0
	self.pan_scroll_px_ = 256.0
	self.show_question_mark_ = false
	self.respawn_actors_spawned_ = false
	self.respawn_door_flash_pending_ = false
	self.respawn_mappy_stage_ = 0
	self.death_sfx_played_ = false
	self.death_life_taken_ = false
	self.death_wave_wait_steps_ = 0
	self.death_tasks_steps_ = 0
	self.clear_cats_hidden_ = false
	self.clear_fanfare_played_ = false
	self.finished_ = false
	self.round_passed_ = false
	self.live_move_x_ = 0
	self.door_pulse_pending_ = false
end

function PlayScene.new(side_choices)
	local self = setmetatable({}, PlayScene)
	self.world_ = MansionWorld.new(side_choices)
	self.bonus_scene_ = BonusRoundScene.new()
	self.difficulty_ = round_difficulty.make_round_difficulty(1)
	self:change_phase("first_round_entry")
	self.entry_stage_ = "black"
	self.start_round_ = 1
	self.hurry_stage_ = 0
	self.hurry_timer_sec_ = 0.0
	self.hurry_banner_wx_ = 0.0
	self.hurry_banner_uy_ = 120.0
	self.hurry_banner_sec_ = 0.0
	self.hurry_end_sec_ = 0.0
	self.story_entry_ = false
	reset_play_state(self)
	self.story_clock_sec_ = 0.0
	self.blink_base_sec_ = 0.0
	self.clear_parked_ = false
	self.high_score_cutoff_ = 0x7FFFFFFF
	self.demo_ = false
	self.single_round_ = false
	self.demo_game_over_shown_ = false
	self.death_shock_step_ = 0
	return self
end

-- Scene interface and accessors.
function PlayScene:name() return self.demo_ and "demo-play" or "play" end
function PlayScene:is_finished() return self.finished_ end
-- A single round ends when it is passed, or like every game when the lives run out.
function PlayScene:is_round_passed() return self.round_passed_ end
function PlayScene:reset_timers() self.world_:reset_timers() end
function PlayScene:advance_timers(dt_sec) self.world_:advance_timers(dt_sec) end
function PlayScene:is_demo() return self.demo_ end
function PlayScene:high_score()
	if self.phase_ == "bonus_round" then
		return self.bonus_scene_:high_score()
	end
	return self.world_:hud().high_score
end
function PlayScene:set_high_score_cutoff(score) self.high_score_cutoff_ = score end
function PlayScene:name_entry_due() return self.world_:hud().score_1up >= self.high_score_cutoff_ end
function PlayScene:final_hud() return self.world_:hud() end
function PlayScene:in_bonus_round() return self.phase_ == "bonus_round" end
function PlayScene:is_game_over_phase() return self.phase_ == "game_over" end
function PlayScene:world() return self.world_ end
function PlayScene:bonus_scene() return self.bonus_scene_ end
function PlayScene:hurry_stage() return self.hurry_stage_ end

function PlayScene:set_start_round(round_number)
	self.start_round_ = clamp(round_number, 1, 99)
end

function PlayScene:start_new_game(high_score, start_round)
	start_round = start_round or 1
	local w = self.world_
	reset_play_state(self)
	self.demo_ = false
	self.single_round_ = false
	self.skills_ = nil
	self.death_shock_step_ = timing.kDeathShockStep
	self:set_start_round(start_round)
	self:setup_round_layout(self.start_round_, 0, high_score, 2)
	if is_bonus_round(self.start_round_) then
		self.story_entry_ = false
		self:change_phase("bonus_round")
		self.bonus_scene_:start_bonus(self.start_round_, 0, high_score, 2, 0)
		return
	end

	self:change_phase("first_round_entry")
	self.entry_stage_ = "black"
	w:set_trampoline_task(false)
	self.story_entry_ = true
	self.story_clock_sec_ = 0.0
	w:items():set_visible(false)
	self:for_power_doors(function(door) door:set_closed_color_idx(0) end)
end

-- One round from the map, from 0 points. how: high_score, the best of this round; reserve_lives;
-- skills, how many the player has won; perfect_gives, the next one, for a bonus round not yet perfect; with_story, with the walk
-- into the mansion. Points give no life here: those of all rounds together do, on the map.
function PlayScene:start_single_round(round, how)
	local high_score, reserve_lives = how.high_score, how.reserve_lives
	self:start_new_game(high_score, round)
	self.single_round_ = true
	local no_lives_left = hud_lib.bonus_life_line_count()
	local hud = self.world_:hud()
	hud.reserve_lives, hud.bonus_lives_given = reserve_lives, no_lives_left
	self.skills_ = Skills.new(how.skills or 0)
	self:hand_skills_to_world()
	self.blink_base_sec_ = 0.0
	if is_bonus_round(round) then
		self.bonus_scene_:start_bonus(round, 0, high_score, reserve_lives, no_lives_left)
		self.bonus_scene_:play_single(how.perfect_gives)
	elseif not how.with_story then
		-- The ROUND card, as after a bonus round.
		self.story_entry_ = false
		self:change_phase("bonus_round")
		self:change_phase("respawn_ready")
	end
end

-- True once, in the step a perfect bonus round gives a skill. The session keeps it.
function PlayScene:take_skill_won()
	return self.phase_ == "bonus_round" and self.bonus_scene_:take_skill()
end

function PlayScene:reset()
	if self.demo_ then
		self:restart_demo()
		return
	end
	self:start_new_game(20000, self.start_round_)
end

-- The sequence constructs scenes up front. Only reset on entry draws a round.
-- with_map: show the game with the round map, its ROUND card, score and skills.
function PlayScene.new_demo(seed, with_map)
	local bag = DemoRounds.new(seed)
	local self = PlayScene.new({ pop = function() return bag:cat_side() end })
	self.demo_rounds_ = bag
	self.demo_ = true
	self.demo_with_map_ = with_map or false
	return self
end

function PlayScene:restart_demo()
	local w = self.world_
	w:reset_timers()
	reset_play_state(self)
	local round, with_map = self.demo_rounds_:next_round(), self.demo_with_map_
	self.skills_ = with_map and Skills.new(kDemoSkills) or nil
	self:setup_round_layout(round, 0, with_map and 0 or 20000, 0, with_map and hud_lib.bonus_life_line_count() or 0)
	self.demo_controls_ = DemoControls.new()
	self.death_shock_step_ = kDemoDeathShockStep
	self.demo_game_over_shown_ = false
	self:change_phase(with_map and "demo_card" or "demo_entry")

	w:set_trampoline_task(false)
	w:set_entry_doorway_open(false)
	w:camera():lock_at(232.0)
	local hud = w:hud()
	hud.score_enabled = with_map
	hud.show_lives = false
end

function PlayScene:demo_decision()
	if self.phase_ ~= "active_play" or self.hurry_stage_ == 1 then return "wait" end
	return self.demo_controls_.reason
end

function PlayScene:finish_demo()
	self.finished_ = true
	self.demo_controls_ = nil
	self.live_move_x_, self.door_pulse_pending_ = 0, false
	self.delayed_sfx_ = {}
	local w = self.world_
	w:door_timer():set_running(false)
	w:drain_rumble(nil)
	w:drain_sfx(nil)
	w:queue_sfx("stop_all")
end

function PlayScene:for_power_doors(fn)
	for _, door in ipairs(self.world_:doors()) do
		if door:is_power() then
			fn(door)
		end
	end
end

function PlayScene:setup_round_layout(round_number, score_1up, high_score, reserve_lives, bonus_lives_given)
	local w = self.world_
	w:load(mansion_layout.make_round_layout(round_number))
	self.difficulty_ = round_difficulty.make_round_difficulty(round_number)
	w:apply_difficulty(self.difficulty_)
	self.hurry_stage_ = 0
	self.hurry_timer_sec_ = self.difficulty_.hurry_first_sec
	self.hurry_banner_wx_ = 0.0
	self.hurry_banner_uy_ = 120.0
	self.hurry_banner_sec_ = 0.0

	w:set_frozen(true)
	w:set_catch_grace(true)
	w:camera():lock_unclamped(256.0)
	w:set_entry_doorway_open(true)
	w:items():set_visible(true)
	self:for_power_doors(function(door) door:set_closed_color_idx(3) end)

	local hud = w:hud()
	hud.score_1up = score_1up
	hud.high_score = max(high_score, score_1up)
	hud.round_number = round_number
	hud.reserve_lives = reserve_lives
	hud.bonus_lives_given = bonus_lives_given or 0
	hud.show_lives = true
	hud.show_1up_label = true
	hud.score_enabled = true
	self:hand_skills_to_world()
end

-- Loading a house clears everything in it. Only the game with the round map has skills.
function PlayScene:hand_skills_to_world()
	self.world_:set_skills(self.skills_)
	self.world_:hud().skills = self.skills_
end

function PlayScene:spawn_round_cats()
	local w = self.world_
	w:spawn_live_cat("goro", "patrol", 385.0, 80.0, -1, 1)
	local n = clamp(self.difficulty_.initial_meowky_count, 1, 7)
	for i = 0, n - 1 do
		local sp = self.difficulty_.meowky_spawns[i + 1]
		local role = (i == 0) and "chaser" or "roamer"
		local idx = w:spawn_live_cat("meowky", role, sp.wx, sp.uy, sp.initial_hdir)
		w:cats()[idx + 1]:set_ai_slot(i)
	end
end

function PlayScene:queue_sfx_after(steps, name)
	self.delayed_sfx_[#self.delayed_sfx_ + 1] = { sec_left = steps * kSimStepSec, name = name }
end

function PlayScene:release_delayed_sfx(dt_sec)
	local list = self.delayed_sfx_
	local i = 1
	while i <= #list do
		list[i].sec_left = list[i].sec_left - dt_sec
		if list[i].sec_left <= kTimeEpsilon then
			self.world_:queue_sfx(list[i].name)
			table.remove(list, i)
		else
			i = i + 1
		end
	end
end

function PlayScene:stop_all_bgm()
	local list = self.delayed_sfx_
	local i = 1
	while i <= #list do
		if list[i].name:sub(1, 5) == "loop:" then
			table.remove(list, i)
		else
			i = i + 1
		end
	end
	self:queue_sfx_after(1, "stop:bgm_main")
	self:queue_sfx_after(1, "stop:bgm_main_hurry")
	local w = self.world_
	w:queue_sfx("stop:bgm_bonus_intro")
	w:queue_sfx("stop:bgm_bonus_play")
	w:queue_sfx("stop:bgm_bonus_end")
end

function PlayScene:set_player_controls(raw_input, door_pressed_edge)
	self.live_move_x_ = raw_input.move_x
	if door_pressed_edge then
		self.door_pulse_pending_ = true
	end
	if self.phase_ == "bonus_round" then
		self.bonus_scene_:set_player_controls(raw_input)
	end
end

function PlayScene:advance(dt_sec)
	if self.finished_ or dt_sec <= 0.0 then
		return max(0.0, dt_sec)
	end
	local w = self.world_
	self.scene_clock_sec_ = self.scene_clock_sec_ + dt_sec
	self:release_delayed_sfx(dt_sec)
	if self.phase_ == "first_round_entry" and self.story_entry_ then
		self.story_clock_sec_ = self.story_clock_sec_ + dt_sec
	end
	if self.demo_ then
		w:advance_timers(dt_sec)
	end
	local remaining = dt_sec
	while remaining > kTimeEpsilon and not self.finished_ do
		local step = steps[self.phase_]
		if not step then error("unknown play phase: " .. tostring(self.phase_)) end
		remaining = step(self, remaining)
	end

	local p = self.phase_
	if p == "first_round_entry" and self.story_entry_ and self.entry_stage_ ~= "black" then
		local t = self.story_clock_sec_ - kStoryBlinkLagSec
		w:hud().show_1up_label = t < 0.0 or timing.one_up_blink_on(t)
	elseif (p == "active_play" or p == "round_clear"
			or ((p == "respawn_ready" or p == "respawn_pre_play") and self.ready_from_ ~= "caught_and_death"))
		and (not self.demo_ or self.demo_with_map_) then
		w:hud().show_1up_label = timing.one_up_blink_on(self.play_elapsed_sec_ + self.blink_base_sec_)
	end
	return self.finished_ and max(0.0, remaining) or 0.0
end

function PlayScene:drain_sfx(out)
	self.world_:drain_sfx(out)
	self.bonus_scene_:drain_sfx(out)
end

function PlayScene:drain_rumble(out)
	if self.demo_ then out = nil end
	self.world_:drain_rumble(out)
	self.bonus_scene_:drain_rumble(out)
end

function PlayScene:phase_name()
	if self.phase_ == "bonus_round" then
		return self.bonus_scene_:phase_name()
	end
	return self.phase_
end

return PlayScene
