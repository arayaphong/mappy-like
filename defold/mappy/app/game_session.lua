-- Port of reimpl/src/app/game_session.hpp / game_session.cpp: the top-level state machine
-- between the attract sequence, the PUSH START screen, the story, play and the name entry.
-- Every scene it drives is the full port (the phase 1 stand-ins were removed in phase 4).

local SceneSequence = require("mappy.core.scene").SceneSequence
local numeric = require "mappy.support.numeric"
local attract_sequence = require "mappy.app.attract_sequence"
local cat_side_script = require "mappy.world.cat_side_script"
local top5_lib = require "mappy.scenes.top5_scene"
local PlayScene = require "mappy.scenes.play_scene"
local CreditScene = require "mappy.scenes.credit_scene"
local StoryIntroScene = require "mappy.scenes.story_intro_scene"
local NameEntryScene = require "mappy.scenes.name_entry_scene"

local clamp = numeric.clamp
local max = math.max

local Mode = { Attract = 0, Credit = 1, StoryIntro = 2, Play = 3, NameEntry = 4 }
local MODE_NAMES = { [0] = "attract", "credit", "story_intro", "play", "name_entry" }

local GameSession = {}
GameSession.__index = GameSession
GameSession.Mode = Mode

function GameSession.new()
	return setmetatable({
		attract_ = SceneSequence.new(),
		credit_scene_ = CreditScene.new(),
		story_intro_scene_ = StoryIntroScene.new(),
		play_scene_ = PlayScene.new(),
		name_entry_scene_ = NameEntryScene.new(),
		top5_ = top5_lib.default_top5_entries(),
		mode_ = Mode.Attract,
		start_round_ = 1,
		high_score_ = 20000,
		last_game_score_ = 0,
		pending_sfx_ = {},
	}, GameSession)
end

-- with_boot_scenes: see attract_sequence.lua. Returns true, or false and the error text.
function GameSession:init(assets_dir, with_boot_scenes)
	local ok, err = attract_sequence.build_attract_sequence(assets_dir, self.attract_, with_boot_scenes)
	if not ok then
		return false, err
	end
	self:reset()
	return true
end

function GameSession:set_start_round(round_number)
	self.start_round_ = clamp(round_number, 1, 99)
	self.play_scene_:set_start_round(self.start_round_)
end

function GameSession:push_top5()
	local top5 = self.attract_:find_scene("top5")
	if top5 then
		top5:set_entries(self.top5_)
		top5:set_high_score(self.high_score_)
	end
end

function GameSession:push_attract_score()
	local title = self.attract_:find_scene("title")
	if title then
		title:set_last_score(self.last_game_score_)
	end
	local starring = self.attract_:find_scene("starring")
	if starring then
		starring:set_last_score(self.last_game_score_)
	end
end

function GameSession:test_set_top5_row(row, score, round)
	if row < 0 or row >= 5 then
		return
	end
	self.top5_[row + 1].score = score
	self.top5_[row + 1].round = round
	self.play_scene_:set_high_score_cutoff(self.top5_[5].score)
	self:push_top5()
end

function GameSession:sync_top5()
	self.high_score_ = max(self.high_score_, self.top5_[1].score)
	self.play_scene_:set_high_score_cutoff(self.top5_[5].score)
	self:push_top5()
end

function GameSession:leave_game(rem_sec)
	local hud = self.play_scene_:final_hud()
	self.last_game_score_ = max(0, hud.score_1up)
	self:push_attract_score()
	self.credit_scene_:enter_from_game_end(self.high_score_, hud.score_1up, hud.round_number)
	self.mode_ = Mode.Credit
	if rem_sec > 1e-12 then
		self.credit_scene_:advance(rem_sec)
	end
end

function GameSession:reset()
	self.last_game_score_ = 0
	self:push_attract_score()
	self:sync_top5()
	self.mode_ = Mode.Attract
	self.attract_:reset()
	self.credit_scene_:reset()
	self.story_intro_scene_:reset()
	self.play_scene_:set_start_round(self.start_round_)
	self.play_scene_:reset()
	self.play_scene_:reset_timers()
	self.pending_sfx_ = {}
end

function GameSession:seek_scene(scene_name)
	self.pending_sfx_ = {}
	if scene_name == "credit" then
		self.mode_ = Mode.Credit
		self.credit_scene_:set_high_score(self.high_score_)
		self.credit_scene_:reset()
		return true
	end
	if scene_name == "story-intro" then
		self.mode_ = Mode.StoryIntro
		self.story_intro_scene_:set_high_score(self.high_score_)
		self.story_intro_scene_:reset()
		return true
	end
	if scene_name == "play" then
		self.mode_ = Mode.Play
		self.play_scene_:start_new_game(self.high_score_, self.start_round_)
		return true
	end
	if scene_name == "bonus" then
		self.mode_ = Mode.Play
		local r = self.start_round_
		local bonus_round = (r >= 3 and numeric.imod(r - 3, 4) == 0) and r or 3
		self.play_scene_:start_new_game(self.high_score_, bonus_round)
		return true
	end
	self.mode_ = Mode.Attract
	return self.attract_:seek_scene(scene_name)
end

function GameSession:skip_to_next_scene()
	local mode = self.mode_
	if mode == Mode.Attract then
		self.attract_:skip_to_next_scene()
	elseif mode == Mode.Credit then
		self.mode_ = Mode.StoryIntro
		self.story_intro_scene_:set_high_score(self.high_score_)
		self.story_intro_scene_:reset()
	elseif mode == Mode.StoryIntro then
		self.mode_ = Mode.Play
		self.play_scene_:start_new_game(self.high_score_, self.start_round_)
	else -- Play, NameEntry
		self.pending_sfx_[#self.pending_sfx_ + 1] = "stop_all"
		self.high_score_ = max(self.high_score_, self.play_scene_:high_score())
		self:push_top5()
		self.mode_ = Mode.Attract
		self.attract_:seek_scene("top5")
	end
end

function GameSession:can_interrupt_attract()
	local cur = self.attract_:current_scene_name()
	return cur ~= "boot-sprite-test" and cur ~= "boot-self-test"
end

-- ev: ControlStepEvents (mappy.core.control_events).
function GameSession:step(dt_sec, ev)
	self.play_scene_:advance_timers(dt_sec)
	cat_side_script.advance_step()
	local mode = self.mode_
	if mode == Mode.Attract then
		if (ev.start1_pressed or ev.p1_door_pressed) and self:can_interrupt_attract() then
			self.credit_scene_:set_high_score(self.high_score_)
			self.credit_scene_:enter_from_attract(self.last_game_score_)
			self.mode_ = Mode.Credit
			return
		end
		self.attract_:advance(dt_sec)
	elseif mode == Mode.Credit then
		if (ev.start1_pressed or ev.p1_door_pressed) and self.credit_scene_:try_begin_start_1p() then
			return
		end
		if ev.p1_input.move_x ~= 0 then
			self.credit_scene_:note_activity()
		end
		local rem = self.credit_scene_:advance(dt_sec)
		if self.credit_scene_:has_waited_too_long() then
			-- Back to the title. The scores stay: 1UP goes to 00 only when a new game starts.
			self:seek_scene("title")
			return
		end
		if self.credit_scene_:is_finished() then
			self.story_intro_scene_:set_high_score(self.high_score_)
			self.story_intro_scene_:reset()
			self.mode_ = Mode.StoryIntro
			if rem > 1e-12 then
				self.story_intro_scene_:advance(rem)
			end
		end
	elseif mode == Mode.StoryIntro then
		local rem = self.story_intro_scene_:advance(dt_sec)
		if self.story_intro_scene_:is_finished() then
			self.play_scene_:start_new_game(self.high_score_, self.start_round_)
			self.mode_ = Mode.Play
			if rem > 1e-12 then
				self.play_scene_:advance(rem)
			end
		end
	elseif mode == Mode.Play then
		local ps = self.play_scene_
		ps:set_player_controls(ev.p1_input, ev.p1_door_pressed)
		ps:note_buttons(ev.p1_door_pressed, ev.start1_pressed)
		local rem = ps:advance(dt_sec)
		self.high_score_ = max(self.high_score_, ps:high_score())
		if ps:is_finished() then
			local hud = ps:final_hud()
			local rank = -1
			if ps:name_entry_due() then
				rank = top5_lib.insert_high_score(self.top5_, hud.score_1up, max(1, hud.round_number))
			end
			if rank >= 0 then
				self.name_entry_scene_:begin(self.top5_, rank, hud)
				self.mode_ = Mode.NameEntry
				if rem > 1e-12 then
					self.name_entry_scene_:advance(rem)
				end
				return
			end
			self.pending_sfx_[#self.pending_sfx_ + 1] = "stop_all"
			self:leave_game(rem)
		end
	elseif mode == Mode.NameEntry then
		local ne = self.name_entry_scene_
		ne:set_controls(ev.p1_input, ev.p1_door_pressed)
		local rem = ne:advance(dt_sec)
		if ne:is_finished() then
			self.top5_ = top5_lib.copy_entries(ne:entries())
			self:sync_top5()
			self.pending_sfx_[#self.pending_sfx_ + 1] = "stop_all"
			self:leave_game(rem)
		end
	end
end

function GameSession:collect_draw_commands(out)
	local mode = self.mode_
	out.shown_scores = nil
	if mode == Mode.Attract then
		-- Every attract screen shows the last game's score and the high score, also the how-to and
		-- the demo: they go back only when a new game or the program starts.
		out.shown_scores = { score_1up = self.last_game_score_, high_score = self.high_score_ }
		self.attract_:collect_draw_commands(out)
	elseif mode == Mode.Credit then
		self.credit_scene_:collect_draw_commands(out)
	elseif mode == Mode.StoryIntro then
		self.story_intro_scene_:collect_draw_commands(out)
	elseif mode == Mode.Play then
		self.play_scene_:collect_draw_commands(out)
	else
		self.name_entry_scene_:collect_draw_commands(out)
	end
end

function GameSession:drain_sfx(out)
	self.attract_:drain_sfx(out)
	self.credit_scene_:drain_sfx(out)
	self.story_intro_scene_:drain_sfx(out)
	self.play_scene_:drain_sfx(out)
	self.name_entry_scene_:drain_sfx(out)
	for _, sfx in ipairs(self.pending_sfx_) do
		out[#out + 1] = sfx
	end
	self.pending_sfx_ = {}
end

function GameSession:drain_rumble(out)
	if self.mode_ == Mode.Play then
		self.play_scene_:drain_rumble(out)
		return
	end
	self.play_scene_:drain_rumble({})
end

function GameSession:is_attract_cycle_finished()
	return self.mode_ == Mode.Attract and self.attract_:is_finished()
end

function GameSession:in_attract_mode() return self.mode_ == Mode.Attract end
function GameSession:in_play_mode() return self.mode_ == Mode.Play end
function GameSession:in_credit_mode() return self.mode_ == Mode.Credit end
function GameSession:mode_index() return self.mode_ end
function GameSession:mode_name() return MODE_NAMES[self.mode_] or "unknown" end
function GameSession:play_scene() return self.play_scene_ end
function GameSession:test_play_scene() return self.play_scene_ end
function GameSession:test_name_entry_scene() return self.name_entry_scene_ end

-- On the attract screens and the PUSH START screen a tap anywhere counts as Start.
function GameSession:tap_is_start()
	return self.mode_ == Mode.Attract or self.mode_ == Mode.Credit
end

function GameSession:can_pause()
	return self.mode_ == Mode.Play and not self.play_scene_:is_game_over_phase()
end

function GameSession:should_start_open_pause()
	return self:can_pause() and not self.play_scene_:is_awaiting_bonus_secret_start()
end

function GameSession:end_current_game()
	if self.mode_ ~= Mode.Play then
		return
	end
	local hud = self.play_scene_:current_hud()
	self.high_score_ = max(self.high_score_, max(self.play_scene_:high_score(), hud.high_score))
	self.last_game_score_ = max(0, hud.score_1up)
	self:push_attract_score()
	self:push_top5()
	self.pending_sfx_[#self.pending_sfx_ + 1] = "stop_all"
	self.credit_scene_:enter_from_game_end(self.high_score_, hud.score_1up, hud.round_number)
	self.mode_ = Mode.Credit
end

local function current_demo(self)
	if self.mode_ ~= Mode.Attract then
		return nil
	end
	local scene = self.attract_:current_scene()
	if scene ~= nil and scene.is_demo ~= nil and scene:is_demo() then
		return scene
	end
	return nil
end

-- The attract demo's world while the demo plays, otherwise nil.
function GameSession:demo_world()
	local demo = current_demo(self)
	return demo and demo:world() or nil
end

function GameSession:demo_cat_unused_decisions()
	if self.mode_ ~= Mode.Attract then
		return -1
	end
	local demo = current_demo(self)
	return demo and demo:demo_cat_unused_decisions() or -1
end

function GameSession:high_score()
	if self.mode_ == Mode.Play then
		return max(self.high_score_, self.play_scene_:high_score())
	end
	return self.high_score_
end

-- The TOP 5 table (during the name entry, with the new row as it is being entered).
function GameSession:top5()
	if self.mode_ == Mode.NameEntry then
		return self.name_entry_scene_:entries()
	end
	return self.top5_
end

return GameSession
