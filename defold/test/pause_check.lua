-- The pause menu (mappy.app.pause_menu) driven by a sequence of inputs, printed in the format of
-- tools/defold/pause-check.cpp "logic", so tests/check_defold_pause.py can compare it with C++.

local pause_lib = require "mappy.app.pause_menu"
local dc = require "mappy.core.draw_commands"

local M = {}

local function g(v)
	return string.format("%.17g", v)
end

local function print_overlay(out, menu)
	local list = dc.frame_draw_list()
	menu:append_draw_commands(list)
	for _, r in ipairs(list.overlay_rects) do
		out[#out + 1] = string.format("rect %s %s %s %s %d %d %d %d", g(r.rel_x), g(r.rel_y), g(r.rel_w), g(r.rel_h),
			r.color.r, r.color.g, r.color.b, r.color.a)
	end
	for _, t in ipairs(list.overlay_texts) do
		out[#out + 1] = string.format("text %s %s %d %d %d %s", g(t.rel_x), g(t.rel_y), t.color.r, t.color.g, t.color.b, t.text)
	end
	for _, i in ipairs(list.overlay_images) do
		out[#out + 1] = string.format("image %s %d %d %d %d %s %s %s %s %d %d", i.image, i.frame_index, i.frame_w,
			i.src_y, i.src_h, g(i.rel_x), g(i.rel_y), g(i.rel_w), g(i.rel_h), i.flip_h and 1 or 0, i.flip_v and 1 or 0)
	end
end

function M.run(seq)
	local menu = pause_lib.PauseMenu.new()
	local out = {}
	for line in seq:gmatch("[^\n]+") do
		local action
		if line == "open" then
			menu:open()
			action = "open"
		else
			local u, d, c, x = line:match("^(%d) (%d) (%d) (%d)$")
			local p = pause_lib.input()
			p.up_pressed = u == "1"
			p.down_pressed = d == "1"
			p.confirm_pressed = c == "1"
			p.cancel_pressed = x == "1"
			action = menu:handle_input(p)
		end
		out[#out + 1] = string.format("step %s %d %d", action, menu:is_open() and 1 or 0, menu:selected_index())
		print_overlay(out, menu)
	end
	return table.concat(out, "\n") .. "\n"
end

return M
