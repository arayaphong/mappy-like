-- The on-screen controls as game.script, touch.gui_script and mappy.render_script share them (one
-- Lua state, shared_state in game.project).

local letterbox = require "mappy.support.letterbox"
local touch_layout = require "mappy.support.touch_layout"

local M = {
	reset_gui = false, -- clear finger ownership and visuals before the next GUI event
	on = false, -- shown: on a touch screen (game.script decides)
	controls = require("mappy.support.touch_controls").new(),
}

-- GUI and render share the latest layout. Replace it on change so a GUI
-- still holding the previous snapshot can detect it, even if render ran first.
local cached, cached_w, cached_h
function M.layout(win_w, win_h)
	local safe = window.get_safe_area()
	if cached and win_w == cached_w and win_h == cached_h then
		local old = cached.insets
		if old.left == safe.inset_left and old.top == safe.inset_top
			and old.right == safe.inset_right and old.bottom == safe.inset_bottom then
			return cached
		end
	end
	local insets = { left = safe.inset_left, top = safe.inset_top,
		right = safe.inset_right, bottom = safe.inset_bottom }
	local at = touch_layout.compute(win_w, win_h, insets)
	at.insets = insets
	cached, cached_w, cached_h = at, win_w, win_h
	return at
end

-- x, y, width and height of the picture in the window, in window pixels from the top left.
function M.picture_rect(win_w, win_h)
	if not M.on then
		return letterbox.rect(win_w, win_h)
	end
	local p = M.layout(win_w, win_h).picture
	return p.x, p.y, p.w, p.h
end

-- Phones and tablets have them from the start, and so does a run with mappy.touch_controls = 1
-- (the web page). Elsewhere the first touch brings them.
function M.wanted_at_start()
	local system = sys.get_sys_info({ ignore_secure = true }).system_name
	return sys.get_config_int("mappy.touch_controls", 0) == 1 or system == "Android" or system == "iPhone OS"
end

return M
