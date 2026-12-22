-- Taps and clicks on the picture: which pause menu item a point picks, and on which screens a tap
-- counts as Start. Run by support_test.lua.

local pause_lib = require "mappy.app.pause_menu"
local GameSession = require "mappy.app.game_session"
local letterbox = require "mappy.support.letterbox"

local M = {}

function M.run(check)
	-- Each item answers over its whole row of the box, and does what choosing it with keys does.
	local rows = { { 132, "resume" }, { 156, "end_game" }, { 180, "quit" } }
	for _, row in ipairs(rows) do
		for _, x in ipairs({ 44, 112, 180 }) do
			for _, dy in ipairs({ -11, 0, 11 }) do
				local menu = pause_lib.PauseMenu.new()
				menu:open()
				local got = menu:tap(x, row[1] + dy)
				check(got == row[2] and not menu:is_open(),
					string.format("pause tap at %d,%d: want %s got %s", x, row[1] + dy, row[2], got))
			end
		end
	end
	-- Elsewhere nothing happens and the menu stays.
	for _, p in ipairs({ { 112, 108 }, { 112, 200 }, { 20, 156 }, { 200, 156 }, { -5, 156 }, { 112, 400 } }) do
		local menu = pause_lib.PauseMenu.new()
		menu:open()
		check(menu:tap(p[1], p[2]) == "none" and menu:is_open() and menu:selected() == 0,
			string.format("pause tap at %d,%d does nothing", p[1], p[2]))
	end
	check(pause_lib.PauseMenu.new():tap(112, 156) == "none", "a closed menu takes no tap")

	-- A tap is Start on the attract screens and the PUSH START screen, and nowhere else.
	local session = GameSession.new()
	check(session:tap_is_start(), "tap starts from the attract screens")
	for scene, want in pairs({ credit = true, ["story-intro"] = false, play = false, bonus = false }) do
		session:seek_scene(scene)
		check(session:tap_is_start() == want, "tap_is_start in " .. scene)
	end

	-- Window points: same shape, wide window (bars left and right), tall window (bars above, below).
	for _, c in ipairs({ { 672, 864, 0.5, 0.5, 112, 144 }, { 672, 864, 0, 1, 0, 288 },
		{ 1344, 864, 0.25, 0, 0, 0 }, { 1344, 864, 0.75, 1, 224, 288 }, { 672, 1728, 0, 0.25, 0, 0 },
		{ 1344, 864, 0, 0.5, -112, 144 } }) do
		local x, y = letterbox.to_picture(c[1], c[2], c[3], c[4])
		check(math.abs(x - c[5]) < 1e-9 and math.abs(y - c[6]) < 1e-9,
			string.format("to_picture %dx%d %g,%g: got %g,%g", c[1], c[2], c[3], c[4], x, y))
	end
end

return M
