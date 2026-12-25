-- Read the UI placements from Defold, using separate rows for lives and rounds.
package.path = "defold/?.lua;" .. package.path
local hud = require "mappy.core.hud"
local dc = require "mappy.core.draw_commands"
local out = dc.reusable_draw_list()
local state = hud.hud_state()
state.show_lives = true

local function icons(round, lives)
	state.round_number, state.reserve_lives = round, lives
	dc.clear(out)
	hud.emit_hud(out, state)
	local row = {}
	for _, cmd in ipairs(out.hud_images) do
		assert(math.abs(cmd.rel_y * 288 - 272) < 1e-6)
		row[#row + 1] = string.format('["%s",%d]', cmd.image:sub(4), math.floor(cmd.rel_x * 224 + 0.5))
	end
	return "[" .. table.concat(row, ",") .. "]"
end

local rounds, lives = {}, {}
for i = 1, 99 do rounds[i] = icons(i, 0) end
for i = 0, 5 do lives[i + 1] = icons(0, i) end
print('{"rounds":[' .. table.concat(rounds, ",") .. '],"lives":[' .. table.concat(lives, ",") .. ']}')
