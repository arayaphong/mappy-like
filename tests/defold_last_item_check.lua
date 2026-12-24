-- D029: the final pickup wins even if a live cat confirms a catch on that step.
package.path = "defold/?.lua;" .. package.path
local Play = require "mappy.scenes.play_scene"
local dt = require("mappy.core.constants").kSimStepSec

local function check(kind, grace, prior, last)
	local scene = Play.new()
	scene:start_new_game(20000, 1)
	scene:enter_active_play()
	local w = scene:world()
	w:set_catch_grace(grace)
	local items = w:items():items()
	for i, item in ipairs(items) do
		item.collected = i > (last and 1 or 2)
	end
	local d = items[1].def
	local lives = w:hud().reserve_lives
	local x = d.wx - d.pickup_left_ext - (prior and 2 or 1)
	w:mappy():spawn(x, d.uy, true, 0)
	scene:set_player_controls({ move_x = 1 }, false)
	w:items():set_visible(true)
	w:spawn_live_cat(kind, kind == "goro" and "patrol" or "chaser", x + 6, d.uy, 1, 1)
	if prior then
		-- Start the real one-step grace window just before the pickup.
		scene:step_active_play(dt)
		assert(w:is_mappy_caught() and not w:is_catch_settled())
		assert(not items[1].collected)
	end
	scene:step_active_play(dt)
	local points = (d.item_type + 1) * 100
	assert(items[1].collected and w:hud().score_1up == points)
	if last then
		assert(scene.phase_ == "round_clear" and not w:is_mappy_caught())
		assert(not w.catch_recheck_ and w.catch_grace_steps_ == 0 and not w.catch_trap_tail_pending_)
		for _ = 1, 600 do
			if scene.phase_ ~= "round_clear" then break end
			scene:step_round_clear(dt)
		end
		assert(w:hud().round_number == 2 and w:hud().reserve_lives == lives)
		assert(w:hud().score_1up == points)
	else
		assert(w:items():remaining_count() == 1 and w:is_mappy_caught())
		if scene.phase_ == "active_play" then scene:step_active_play(dt) end
		assert(scene.phase_ == "caught_and_death")
	end
end

for _, kind in ipairs({ "meowky", "goro" }) do
	for _, last in ipairs({ true, false }) do
		check(kind, false, false, last)
		check(kind, true, false, last)
		check(kind, true, true, last)
	end
end
print("ok: 12 pickup/catch cases including grace, score, lives and next round")
