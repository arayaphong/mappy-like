
-- D019: deterministic display cadence. Only the staged copy contains timers.
local Renderer = require "main.drawlist_renderer"
local dc = require "mappy.core.draw_commands"
local hz = sys.get_config_int("mappy.profile_hz", 120)
assert(hz == 60 or hz == 120)
local rounds = { 1, 3, 8, 8 }
local labels = { "R1", "B3", "R8", "MIX" }
local index, tick, phase, fresh, stats = 0, 0, 0, false, nil
local results = {}
local collect = game.collect_picture

-- MIX adds one cycling door and one bouncing strip to the R8 draw list.
-- Leave simulation and collision state untouched.
function game.collect_picture(self, list)
	collect(self, list)
	fresh = true
	if index ~= 4 then return end
	local door = dc.door_cmd()
	door.rel_x, door.rel_y = 0.45, 0.32
	door.previous_swing = math.abs(phase % 12 - 6) / 2
	door.swing = math.abs((phase + 1) % 12 - 6) / 2
	table.insert(list.bg_doors, door)
	local strip = dc.trampoline_cmd()
	strip.rel_x, strip.rel_y, strip.rel_w = 0.45, 0.66, 28 / 224
	strip.previous_dip = math.sin(phase * math.pi / 8)
	strip.dip = math.sin((phase + 1) * math.pi / 8)
	table.insert(list.bg_trampolines, strip)
	phase = phase + 1
end

local function start(self)
	index, tick, phase = index + 1, 0, 0
	self.audio:stop_all()
	math.randomseed(2)
	self.session:set_start_round(rounds[index])
	assert(self.session:seek_scene(index == 2 and "bonus" or "play"))
	game.reset_input_state(self)
	self.sim_accum, self.redraw = 0, true
	stats = { draws = 0, extra = 0, geo = 0, stream = 0, send = 0, mid = 0 }
	results[index] = stats
end

local function report(self)
	self.audio:stop_all()
	local list = dc.frame_draw_list()
	local function line(y, text, cyan)
		local c = cyan and dc.rgb(0, 255, 255) or dc.rgb()
		table.insert(list.fg_texts, dc.text_cmd(text, (224 - #text * 8) / 448, y / 288, c))
	end
	line(12, "D019  /  " .. hz .. " HZ SIM", true)
	line(36, "          R1   B3   R8  MIX", true)
	local function row(y, label, key)
		local text = string.format("%-7s", label)
		for _, r in ipairs(results) do text = text .. string.format("%5d", math.floor(r[key] + 0.5)) end
		line(y, text)
	end
	row(55, "DRAW", "draws")
	row(73, "EXTRA", "extra")
	line(98, "US PER UPDATE", true)
	row(117, "GEO", "geo")
	row(135, "STREAM", "stream")
	row(153, "SEND", "send")
	row(171, "TOTAL", "total")
	row(189, "EXTRA", "mid")
	line(220, "EXTRA IN TOTAL", true)
	line(251, "TAKE A SCREENSHOT")
	self.draw_list = list
	self.renderer:frame(list, 1)
	self.redraw = false
	if sys.get_config_int("mappy.profile_exit", 0) == 1 then
		for i, r in ipairs(results) do
			io.write(string.format("D019 %d %s %d %d %.3f %.3f %.3f %.3f %.3f\n",
				hz, labels[i], r.draws, r.extra, r.geo, r.stream, r.send, r.total, r.mid))
		end
		io.flush()
		sys.exit(0)
	end
end

function update(self, dt)
	if not self.session then return end
	if tick == 14 * hz then
		if self.redraw then
			self.renderer:frame(self.draw_list, 1)
			self.redraw = false
		end
		return
	end
	if index == 0 then start(self) end
	fresh, Renderer.geometry = false, nil
	game.update(self, 1 / hz)
	tick = tick + 1
	if tick > 2 * hz and Renderer.geometry then
		local g, s, u = Renderer.geometry, Renderer.stream, Renderer.submit
		stats.draws = stats.draws + 1
		stats.geo, stats.stream, stats.send = stats.geo + g, stats.stream + s, stats.send + u
		if not fresh then
			stats.extra = stats.extra + 1
			stats.mid = stats.mid + g + s + u
		end
	end
	if tick == 14 * hz then
		local scale = 1e6 / (12 * hz)
		stats.geo, stats.stream = stats.geo * scale, stats.stream * scale
		stats.send, stats.mid = stats.send * scale, stats.mid * scale
		stats.total = stats.geo + stats.stream + stats.send
		if index == #rounds then report(self) else start(self) end
	end
end

function on_input() return true end
