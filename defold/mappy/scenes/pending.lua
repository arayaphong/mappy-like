-- Stand-ins for the scenes and the world that are not ported yet (docs/defold-port-plan.md,
-- phases 2-4). They have the methods the game session and the headless runner call, so those two
-- are ported in full now and trace files already have every field; but nothing moves: a pending
-- scene never finishes, draws nothing and plays no sound, and the pending world is empty.
-- Each stand-in is removed when its scene is ported (see the phase list in the plan).

local hud_lib = require "mappy.core.hud"
local top5_lib = require "mappy.scenes.top5_scene"
local round_difficulty = require "mappy.world.round_difficulty"

local M = {}

local function noop() end

local pending_bonus

-- Scene (core/scene.hpp interface).
local PendingScene = {}
PendingScene.__index = PendingScene

function M.scene(name)
	return setmetatable({ name_ = name }, PendingScene)
end

function PendingScene:name() return self.name_ end
PendingScene.reset = noop
function PendingScene:advance(dt_sec) return 0.0 end
function PendingScene:is_finished() return false end
PendingScene.collect_draw_commands = noop
PendingScene.drain_sfx = noop
-- TitleScene / StarringScene
PendingScene.set_last_score = noop
-- Top5Scene
PendingScene.set_entries = noop
PendingScene.set_high_score = noop

-- CreditScene
function M.credit_scene()
	local s = M.scene("credit")
	s.enter_from_attract = noop
	s.enter_from_game_end = noop
	s.try_begin_start_1p = function() return false end
	return s
end

-- StoryIntroScene
function M.story_intro_scene()
	return M.scene("story-intro")
end

-- NameEntryScene
function M.name_entry_scene()
	local s = M.scene("name-entry")
	s.entries_ = top5_lib.default_top5_entries()
	s.begin = function(self, entries, rank, hud) self.entries_ = top5_lib.copy_entries(entries) end
	s.entries = function(self) return self.entries_ end
	s.set_controls = noop
	return s
end

-- The world's actors, as the snapshot reads them (world/*.hpp accessors).
local function pending_mappy()
	return {
		state_name = function() return "inactive" end,
		wx = function() return 0.0 end,
		uy = function() return 0.0 end,
		facing_right = function() return true end,
		shaft_idx = function() return 0 end,
		rise_aim_dir = function() return 0 end,
		set_position = noop,
		set_facing_right = noop,
		test_start_shaft_fall = noop,
		test_place_on_floor = noop,
	}
end

local function pending_world()
	local hud = hud_lib.hud_state()
	local mappy = pending_mappy()
	local items = {
		remaining_count = function() return 0 end,
		completed_pairs = function() return 0 end,
		active_blink_pair = function() return -1 end,
		any_badge_showing = function() return false end,
		items = function() return {} end,
	}
	local gosenzo = {
		is_active = function() return false end,
		state_name = function() return "inactive" end,
		wx = function() return 0.0 end,
		uy = function() return 0.0 end,
		test_place_walking = noop,
	}
	local microwave = {
		is_active = function() return false end,
		is_score_active = function() return false end,
		wx = function() return 0.0 end,
		dir = function() return 0 end,
	}
	local camera = { scroll_px = function() return 0.0 end }
	local empty = {}
	return {
		hud = function() return hud end,
		is_mappy_caught = function() return false end,
		mappy = function() return mappy end,
		cats = function() return empty end,
		gosenzo = function() return gosenzo end,
		microwave = function() return microwave end,
		trampolines = function() return empty end,
		bells = function() return empty end,
		trap_floors = function() return empty end,
		doors = function() return empty end,
		items = function() return items end,
		camera = function() return camera end,
	}
end

-- BonusRoundScene, as the snapshot reads it.
pending_bonus = function(round, high_score)
	local empty = {}
	return {
		phase_name = function() return "pending" end,
		round_number = function() return round end,
		score_1up = function() return 0 end,
		high_score = function() return high_score end,
		reserve_lives = function() return 0 end,
		camera_scroll_px = function() return 0.0 end,
		balloons_remaining = function() return 0 end,
		mappy_state_name = function() return "inactive" end,
		mappy_wx = function() return 0.0 end,
		mappy_uy = function() return 0.0 end,
		mappy_facing_right = function() return true end,
		shaft_idx = function() return 0 end,
		trampolines = function() return empty end,
	}
end

-- PlayScene (the demo in the attract sequence too).
function M.play_scene(demo)
	local s = M.scene(demo and "demo-play" or "play")
	s.world_ = pending_world()
	s.hud_ = s.world_.hud()
	s.set_start_round = noop
	s.reset_timers = noop
	s.advance_timers = noop
	s.bonus_ = nil
	-- As PlayScene::start_new_game: a bonus round as the first round starts in the bonus round.
	s.start_new_game = function(self, high_score, start_round)
		self.bonus_ = nil
		if round_difficulty.is_bonus_round(start_round) then
			self.bonus_ = pending_bonus(start_round, high_score)
		end
	end
	s.reset = function(self) self.bonus_ = nil end
	s.in_bonus_round = function(self) return self.bonus_ ~= nil end
	s.bonus_scene = function(self) return self.bonus_ end
	s.set_player_controls = noop
	s.note_buttons = noop
	s.set_high_score_cutoff = noop
	s.drain_rumble = noop
	s.high_score = function(self) return self.hud_.high_score end
	s.final_hud = function(self) return self.hud_ end
	s.current_hud = function(self) return hud_lib.copy_hud_state(self.hud_) end
	s.name_entry_due = function() return false end
	s.is_game_over_phase = function() return false end
	s.is_awaiting_bonus_secret_start = function() return false end
	s.is_demo = function() return demo == true end
	s.world = function(self) return self.world_ end
	s.test_world = s.world
	s.demo_cat_unused_decisions = function() return 0 end
	s.phase_name = function(self)
		return self.bonus_ and self.bonus_:phase_name() or "pending"
	end
	s.hurry_stage = function() return 0 end
	s.test_force_clear = noop
	s.test_set_hurry_steps = noop
	local bonus = {
		test_pop_goro_balloon = noop,
		test_pop_red_balloons = noop,
		test_set_pop_count = noop,
		test_set_course_round = noop,
	}
	s.test_bonus_scene = function() return bonus end
	return s
end

return M
