-- Stand-ins for the scenes that are not ported yet (docs/defold-port-plan.md, phase 4: credit,
-- story intro, name entry, bonus round). They have the methods the game session, the play scene
-- and the headless runner call, so trace files already have every field; but nothing moves: a
-- pending scene never finishes, draws nothing and plays no sound.
-- Each stand-in is removed when its scene is ported (see the phase list in the plan).

local top5_lib = require "mappy.scenes.top5_scene"

local M = {}

local function noop() end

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

-- BonusRoundScene (scenes/bonus_round_scene.hpp), as the play scene and the snapshot use it.
function M.bonus_round_scene()
	local empty = {}
	local b = {
		round_ = 0, score_ = 0, high_ = 0, lives_ = 0, given_ = 0,
	}
	function b:start_bonus(round, score, high, lives, given)
		self.round_, self.score_, self.high_, self.lives_, self.given_ = round, score, high, lives, given
	end
	b.set_player_controls = noop
	b.note_buttons = noop
	function b:advance(dt_sec) return 0.0 end
	function b:is_finished() return false end
	b.drain_sfx = noop
	b.drain_rumble = noop
	b.collect_draw_commands = noop
	function b:is_awaiting_secret_start() return false end
	function b:phase_name() return "pending" end
	function b:round_number() return self.round_ end
	function b:score_1up() return self.score_ end
	function b:high_score() return self.high_ end
	function b:reserve_lives() return self.lives_ end
	function b:bonus_lives_given() return self.given_ end
	function b:elapsed_sec() return 0.0 end
	function b:camera_scroll_px() return 0.0 end
	function b:balloons_remaining() return 0 end
	function b:mappy_state_name() return "inactive" end
	function b:mappy_wx() return 0.0 end
	function b:mappy_uy() return 0.0 end
	function b:mappy_facing_right() return true end
	function b:shaft_idx() return 0 end
	function b:trampolines() return empty end
	b.test_pop_goro_balloon = noop
	b.test_pop_red_balloons = noop
	b.test_set_pop_count = noop
	b.test_set_course_round = noop
	return b
end

return M
