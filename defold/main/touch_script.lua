-- Test runs of the on-screen controls (tests/check_defold_touch.py): with "touch_script FILE" in
-- the run arguments the game takes fingers from FILE, one simulation step per picture, and writes
-- what it got to "touch_log FILE". The fingers go through touch.gui_script's own on_input.
-- Lines of the script, F the picture they belong to, x y window pixels from the top left:
--   F size W H                 resize the window
--   F finger ID down|move|up|tap x y      tap: down and up between two pictures
--   F mouse down|move|up x y
--   F key NAME down|up|tap     a key action of game.input_binding, such as key_back
--   F end                      quit

local M = {}

local Script = {}
Script.__index = Script

function M.open(args)
	if not args.touch_script then
		return nil
	end
	local self = setmetatable({ at = {}, now = 0, fingers = {} }, Script)
	for line in io.lines(args.touch_script) do
		local words = {}
		for word in line:gmatch("%S+") do words[#words + 1] = word end
		local frame = tonumber(words[1])
		self.at[frame] = self.at[frame] or {}
		table.insert(self.at[frame], words)
	end
	self.log = assert(io.open(args.touch_log, "w"))
	return self
end

-- An action as the engine gives it: in units of the display setting, from the bottom left.
local function action(id, how, x, y)
	local win_w, win_h = window.get_size()
	return { id = id, pressed = how == "down" or how == "tap", released = how == "up" or how == "tap",
		x = x / win_w * sys.get_config_int("display.width"),
		y = (win_h - y) / win_h * sys.get_config_int("display.height") }
end

local function send(action_id, what)
	msg.post("touch#gui", "test_input", { action_id = action_id, action = what })
end

-- Before each picture: the events that belong to it.
function Script:play(controls)
	local moved = {}
	for _, words in ipairs(self.at[self.now] or {}) do
		local kind = words[2]
		if kind == "size" then
			window.set_size(tonumber(words[3]), tonumber(words[4]))
		elseif kind == "mouse" then
			send("touch", action(nil, words[3], tonumber(words[4]), tonumber(words[5])))
		elseif kind == "key" then
			controls:on_input(words[3], words[4] ~= "up", words[4] ~= "down", 1)
		elseif kind == "finger" then
			moved[tonumber(words[3])] = action(tonumber(words[3]), words[4], tonumber(words[5]), tonumber(words[6]))
		elseif kind == "end" then
			self.log:close()
			sys.exit(0)
		end
	end
	-- All fingers on the screen come together each time, and the first one also as "touch".
	for id, a in pairs(moved) do self.fingers[id] = a end
	local list = {}
	for id = 0, 9 do
		if self.fingers[id] then list[#list + 1] = self.fingers[id] end
	end
	if #list > 0 then
		if self.fingers[0] then send("touch", self.fingers[0]) end
		send("touch_multi", { touch = list })
	end
	for id, a in pairs(self.fingers) do
		self.fingers[id] = not a.released and { id = id, x = a.x, y = a.y, pressed = false, released = false } or nil
	end
	self.now = self.now + 1
end

-- After each picture: a line when the window, the screen, the menu or a held control changed.
function Script:note(mode, menu, keys)
	local win_w, win_h = window.get_size()
	local held = {}
	for _, name in ipairs({ "p1_left", "p1_right", "p1_button", "start1" }) do
		if keys[name] then held[#held + 1] = name end
	end
	local line = string.format("%dx%d %s %s %s", win_w, win_h, mode,
		menu:is_open() and "menu" .. menu:selected() or "-", #held > 0 and table.concat(held, "+") or "-")
	if line ~= self.last then
		self.last = line
		self.log:write(self.now - 1, " ", line, "\n")
		self.log:flush()
	end
end

local function same(a, b)
	if type(a) ~= "table" or type(b) ~= "table" then
		return a == b
	end
	for k, v in pairs(a) do
		if not same(v, b[k]) then return false end
	end
	for k in pairs(b) do
		if a[k] == nil then return false end
	end
	return true
end

-- The picture on screen must be the one the game would draw now (game.script does not draw again
-- when it thinks nothing changed).
function Script:check_picture(on_screen, now)
	if not same(on_screen, now) then
		self.log:write("old-picture ", self.now - 1, "\n")
		self.log:flush()
	end
end

return M
