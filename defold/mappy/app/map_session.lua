-- The game as the player opens it: title, name, round map, one round, back to the map
-- (docs/world-map-plan.md and D105 in defold/divergences.yaml).
-- GameSession keeps the original order for the runs compared with the baseline.

local event_queue = require "mappy.core.event_queue"
local SceneSequence = require("mappy.core.scene").SceneSequence
local attract_sequence = require "mappy.app.attract_sequence"
local Progress = require "mappy.app.progress"
local Skills = require "mappy.world.skills"
local EndingScene = require "mappy.scenes.ending_scene"
local PlayScene = require "mappy.scenes.play_scene"
local PlayerNameScene = require "mappy.scenes.player_name_scene"
local StoryIntroScene = require "mappy.scenes.story_intro_scene"
local WorldMapScene = require "mappy.scenes.world_map_scene"

local MapSession = {}
MapSession.__index = MapSession

-- saved: the data of an earlier save, or nil. save: called with the data after each change.
function MapSession.new(saved, save, side_choices)
	local progress = Progress.new(saved)
	return setmetatable({
		progress_ = progress,
		save_ = save or function() end,
		attract_ = SceneSequence.new(),
		name_scene_ = PlayerNameScene.new(),
		map_scene_ = WorldMapScene.new(progress),
		story_intro_scene_ = StoryIntroScene.new(),
		side_choices_ = side_choices,
		ending_scene_ = EndingScene.new(),
		play_scene_ = PlayScene.new(side_choices),
		mode_ = "attract",
		round_ = progress:last_open(),
		pending_sfx_ = {},
	}, MapSession)
end

function MapSession:init(assets_dir, _, demo_seed)
	local ok, err = attract_sequence.build_attract_sequence(assets_dir, self.attract_, false, demo_seed, true)
	if not ok then return false, err end
	self:reset()
	return true
end

-- Only GameSession starts at a chosen round. Here the map does.
function MapSession:set_start_round() end

local function leave_demo(self)
	local demo = self:demo_scene()
	if demo then demo:finish_demo() end
end

function MapSession:reset()
	leave_demo(self)
	self.mode_ = "attract"
	self.attract_:reset()
	self.play_scene_:reset()
	self.play_scene_:reset_timers()
	self.pending_sfx_ = {}
end

local function silence(self) self.pending_sfx_[#self.pending_sfx_ + 1] = "stop_all" end
local function save(self) self.save_(self.progress_:data()) end

local function open_map(self, just_passed, lives_won)
	self.map_scene_:enter(self.round_, self.progress_:start_lives(), just_passed, lives_won)
	self.mode_ = "world_map"
end

local function open_name(self)
	self.name_scene_:reset()
	self.mode_ = "player_name"
end

local function open_ending(self, lives_won)
	self.ending_scene_:reset()
	self.ending_lives_won_ = lives_won
	self.mode_ = "ending"
end

function MapSession:seek_scene(scene_name)
	leave_demo(self)
	self.pending_sfx_ = {}
	if scene_name == "player-name" then
		open_name(self)
		return true
	elseif scene_name == "world-map" then
		open_map(self)
		return true
	elseif scene_name == "ending" then
		open_ending(self)
		return true
	end
	self.mode_ = "attract"
	return self.attract_:seek_scene(scene_name)
end

local function play_round(self, with_story)
	local progress, round = self.progress_, self.round_
	self.play_scene_:start_single_round(round, {
		high_score = progress:best_score(round), reserve_lives = progress:start_lives(),
		skills = progress:skill_count(), with_story = with_story,
		perfect_gives = not progress:is_perfect(round) and Skills.kRewards[progress:skill_count() + 1] or nil,
	})
	self.mode_ = "play"
end

local function start_round(self)
	-- The story and the walk into the first mansion belong to a player who is new here.
	if self.round_ == 1 and self.progress_:cleared() == 0 then
		self.story_intro_scene_:set_high_score(self.progress_:best_score(self.round_))
		self.story_intro_scene_:set_reserve_lives(self.progress_:start_lives())
		self.story_intro_scene_:reset()
		self.mode_ = "story_intro"
	else
		play_round(self, false)
	end
end

-- Back to the map. Every round starts with all lives: a lost one counts only in its round.
local function leave_round(self, passed)
	local progress, hud = self.progress_, self.play_scene_:current_hud()
	local opens = passed and self.round_ == progress:last_open() and not progress:all_cleared()
	local lives_before = progress:start_lives()
	local better = progress:record(self.round_, hud.score_1up)
	local lives_won = progress:start_lives() - lives_before
	if passed then progress:pass(self.round_) end
	if passed or better then save(self) end
	silence(self)
	if passed and self.round_ == Progress.kRounds then
		open_ending(self, lives_won)
	else
		open_map(self, opens, lives_won)
	end
end

local function step_attract(self, dt_sec, pressed)
	if pressed then
		leave_demo(self)
		if self.progress_:name() then open_map(self) else open_name(self) end
	else
		self.attract_:advance(dt_sec)
	end
end

local function step_name(self, dt_sec, input, pressed)
	local scene = self.name_scene_
	scene:advance(dt_sec, input.move_x, pressed, input.move_y)
	if scene:is_finished() then
		self.progress_:set_name(scene:player_name())
		save(self)
		silence(self)
		open_map(self)
	elseif scene:has_waited_too_long() then
		self:seek_scene("title")
		silence(self)
	end
end

local function step_map(self, dt_sec, move_x, pressed)
	local scene = self.map_scene_
	scene:advance(dt_sec, move_x, pressed)
	self.round_ = scene:round()
	if scene:is_leaving() then
		start_round(self)
	elseif scene:has_waited_too_long() then
		self:seek_scene("title")
	end
end

-- ev: ControlStepEvents (mappy.core.control_events).
function MapSession:step(dt_sec, ev)
	self.play_scene_:advance_timers(dt_sec)
	if self.side_choices_ then self.side_choices_.advance_step() end
	local mode = self.mode_
	local pressed = ev.start1_pressed or ev.p1_door_pressed
	if mode == "attract" then
		step_attract(self, dt_sec, pressed)
	elseif mode == "player_name" then
		step_name(self, dt_sec, ev.p1_input, pressed)
	elseif mode == "world_map" then
		step_map(self, dt_sec, ev.p1_input.move_x, pressed)
	elseif mode == "ending" then
		self.ending_scene_:advance(dt_sec, pressed)
		if self.ending_scene_:is_finished() then
			silence(self)
			open_map(self, false, self.ending_lives_won_)
		end
	elseif mode == "story_intro" then
		self.story_intro_scene_:advance(dt_sec)
		if self.story_intro_scene_:is_finished() then play_round(self, true) end
	else
		local ps = self.play_scene_
		ps:set_player_controls(ev.p1_input, ev.p1_door_pressed)
		ps:advance(dt_sec)
		if ps:take_skill_won() then
			self.progress_:set_perfect(self.round_)
			save(self)
		end
		if ps:is_finished() then leave_round(self, ps:is_round_passed()) end
	end
end

local function current_scene(self)
	local mode = self.mode_
	return mode == "attract" and self.attract_ or mode == "player_name" and self.name_scene_
		or mode == "world_map" and self.map_scene_ or mode == "story_intro" and self.story_intro_scene_
		or mode == "ending" and self.ending_scene_ or self.play_scene_
end

function MapSession:collect_draw_commands(out)
	out.player_name = self.progress_:name()
	out.best_label, out.hide_credit = "ROUND SCORE", true
	-- Before the map no round is chosen yet, and the ending belongs to all of them.
	-- The demo is nobody's game: it counts its round, and no player has a total there.
	local demo = self:demo_scene()
	out.hide_scores = not demo and (self.mode_ == "attract" or self.mode_ == "ending")
	out.score_name, out.only_best = demo and "DEMO" or nil, demo ~= nil
	-- In a round the high score of all rounds stands under the name, and ROUND SCORE counts.
	local mode = self.mode_
	out.shown_scores = (mode == "play" or mode == "story_intro") and {
		score_1up = self.progress_:total_score(),
		high_score = mode == "play" and self.play_scene_:current_hud().score_1up or 0,
	} or demo and { score_1up = 0, high_score = demo:current_hud().score_1up } or nil
	-- The skills have the corner of the round flags.
	out.hide_round = mode == "play" or mode == "story_intro" or demo ~= nil
	current_scene(self):collect_draw_commands(out)
end

function MapSession:drain_sfx(out)
	-- The silence between two scenes comes before the sounds of the new one.
	self.attract_:drain_sfx(out)
	self.story_intro_scene_:drain_sfx(out)
	self.play_scene_:drain_sfx(out)
	event_queue.drain(self.pending_sfx_, out)
	self.name_scene_:drain_sfx(out)
	self.map_scene_:drain_sfx(out)
	self.ending_scene_:drain_sfx(out)
end

function MapSession:drain_rumble(out)
	self.play_scene_:drain_rumble(self.mode_ == "play" and out or nil)
end

function MapSession:is_attract_cycle_finished() return self.mode_ == "attract" and self.attract_:is_finished() end
function MapSession:in_attract_mode() return self.mode_ == "attract" end
function MapSession:in_play_mode() return self.mode_ == "play" end
function MapSession:mode_name() return self.mode_ end
function MapSession:play_scene() return self.play_scene_ end
function MapSession:map_scene() return self.map_scene_ end
function MapSession:progress() return self.progress_ end

function MapSession:demo_scene()
	if self.mode_ ~= "attract" then return nil end
	local scene = self.attract_:current_scene()
	return scene and scene.is_demo and scene:is_demo() and scene or nil
end

function MapSession:can_end_game() return self.mode_ == "play" and not self.play_scene_:is_game_over_phase() end

-- What the pause menu offers here (mappy/app/pause_menu.lua).
function MapSession:menu_kind()
	if self:can_end_game() then return "round" end
	return self.mode_ == "world_map" and "map" or nil
end

-- MAP in the pause menu.
function MapSession:end_current_game()
	if self:can_end_game() then leave_round(self, false) end
end

-- RESET in the pause menu.
function MapSession:reset_player()
	self.progress_:clear()
	self.round_ = 1
	save(self)
	silence(self)
	open_name(self)
end

return MapSession
