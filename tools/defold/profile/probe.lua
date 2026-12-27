
-- Appended to the staged game.script only. No overlay or logging during sampling.
local normal_update = game.update
local dc = require "mappy.core.draw_commands"
local scale = require("generated.atlas_map").render_scale or 1
local scenes = { { "play", 1 }, { "bonus", 3 }, { "play", 8 } }
local results = {}
local warmup, duration = 2, 12
local index, ready, start, last, cpu, peak, sweeps, frames
local marker = setmetatable({}, { __mode = "v" })

local function start_scene(self, i)
	index = i
	self.audio:stop_all()
	math.randomseed(2)
	self.session:set_start_round(scenes[i][2])
	assert(self.session:seek_scene(scenes[i][1]))
	game.reset_input_state(self)
	self.sim_accum, self.redraw = 0, true
	ready, start = socket.gettime() + warmup, nil
end

local function report(self)
	self.audio:stop_all()
	local list = dc.frame_draw_list()
	local function line(y, text, highlight)
		local color = highlight and dc.rgb(0, 255, 255) or dc.rgb()
		local x = math.floor((224 - #text * 8) / 2)
		table.insert(list.fg_texts, dc.text_cmd(text, x / 224, y / 288, color))
	end
	line(12, "D060 " .. scale .. "X FRAME / 12 SEC", true)
	line(36, "         R1    B3    R8", true)
	local function row(y, label, key, fmt)
		local f = "%-7s" .. fmt .. fmt .. fmt
		line(y, string.format(f, label, results[1][key], results[2][key], results[3][key]))
	end
	row(54, "FPS", "fps", "%6.1f")
	row(72, "P50 MS", "p50", "%6.1f")
	row(90, "P95 MS", "p95", "%6.1f")
	row(108, "P99 MS", "p99", "%6.1f")
	row(126, "MAX MS", "max", "%6.1f")
	row(144, "CPU MS", "cpu", "%6.2f")
	row(162, "LUA MB", "peak", "%6.2f")
	row(180, "GC OBS", "sweeps", "%6d")
	line(206, "CPU TIME PER FRAME", true)
	line(222, "LUA HEAP PEAK", true)
	line(252, "TAKE A SCREENSHOT")
	self.renderer:frame(list, 1)
	self.draw_list = list
	index = 0
	if sys.get_config_int("mappy.profile_exit", 0) == 1 then
		for _, cmd in ipairs(list.fg_texts) do io.write(cmd.text, "\n") end
		io.flush()
		sys.exit(0)
	end
end

function update(self, dt)
	if not self.session then return end
	if not index then start_scene(self, 1) end
	if index == 0 then
		if self.redraw then
			self.renderer:frame(self.draw_list, 1)
			self.redraw = false
		end
		return
	end
	local now = socket.gettime()
	if start then
		local gap = now - last
		if gap <= 0 or gap > 1 then
			-- Never fold a background interval or a clock jump into a run.
			start_scene(self, index)
			return
		end
		last = now
		frames[#frames + 1] = gap * 1000
		peak = math.max(peak, collectgarbage("count"))
		if not marker[1] then
			sweeps = sweeps + 1
			marker[1] = {}
		end
		local elapsed = now - start
		if elapsed >= duration then
			local n = #frames
			local cpu_ms = (os.clock() - cpu) * 1000 / n
			table.sort(frames)
			results[index] = { fps = n / elapsed, cpu = cpu_ms, peak = peak / 1024, sweeps = sweeps,
				p50 = frames[math.ceil(n * 0.5)], p95 = frames[math.ceil(n * 0.95)],
				p99 = frames[math.ceil(n * 0.99)], max = frames[n] }
			if index == #scenes then report(self) else start_scene(self, index + 1) end
			return
		end
	elseif now >= ready then
		frames, sweeps, marker[1] = {}, 0, {}
		peak = collectgarbage("count")
		start, last, cpu = now, now, os.clock()
	end
	normal_update(self, dt)
end

-- Keep keyboard and gamepad actions out of the automatic run.
function on_input(self, action_id, action)
	return true
end
