
-- D060: deterministic display cadence. Only the staged copy contains timers.
local Renderer = require "main.drawlist_renderer"
local Actors = require "main.renderer.actors"
local Batch = require "main.renderer.batch"
local Doors = require "main.renderer.doors"
local dc = require "mappy.core.draw_commands"
local scale = require("generated.atlas_map").render_scale or 1
local sim_step = require("mappy.core.constants").kSimStepSec
local hz = sys.get_config_int("mappy.profile_hz", 120)
assert(hz == 60 or hz == 120)
local rounds = { 1, 3, 8, 8 }
local labels = { "R1", "B3", "R8", "MIX" }
local times = { "actors", "doors", "geo", "stream", "send", "total" }
local index, tick, phase, fresh, stats = 0, 0, 0, false, nil
local results = {}
local collect = game.collect_picture

-- Install timers only in this probe's Lua state. A timed pass can return
-- a visibility or motion flag, which must also reach the coordinator.
local meter = {}
local function measure(module, name, key)
	local run = assert(module[name], "D060 missing renderer function: " .. name)
	module[name] = function(...)
		local before = socket.gettime()
		local result = run(...)
		meter[key] = meter[key] + (socket.gettime() - before)
		return result
	end
end

for _, name in ipairs({ "draw_player", "draw_goro", "draw_meowky", "draw_gosenzo" }) do
	measure(Actors, name, "actors")
end
measure(Doors, "draw", "doors")
measure(Batch, "submit", "send")
measure(Batch, "upload_all", "upload")

local frame = Renderer.frame
function Renderer:frame(draw, fraction)
	meter.actors, meter.doors, meter.send, meter.upload = 0, 0, 0, 0
	local started = socket.gettime()
	frame(self, draw, fraction)
	meter.total = socket.gettime() - started
	meter.geo = meter.total - meter.upload - meter.actors - meter.doors
	meter.stream = meter.upload - meter.send
end

-- MIX also exercises Gosenzo without waiting for HURRY in the idle run.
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
	local coin = dc.image_cmd(list)
	coin.image, coin.gosenzo_act, coin.motion_sec = "sprites/gosenzo", 1, phase * sim_step
	coin.rel_x, coin.rel_y = 0.5, 0.5
	table.insert(list.sprites, coin)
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
	stats = { draws = 0, extra = 0, mid = 0 }
	for _, key in ipairs(times) do stats[key] = 0 end
	results[index] = stats
end

local function report(self)
	self.audio:stop_all()
	local list = dc.frame_draw_list()
	local function line(y, text, cyan)
		local c = cyan and dc.rgb(0, 255, 255) or dc.rgb()
		table.insert(list.fg_texts, dc.text_cmd(text, (224 - #text * 8) / 448, y / 288, c))
	end
	line(12, "D060 " .. scale .. "X / " .. hz .. " HZ SIM", true)
	line(36, "          R1   B3   R8  MIX", true)
	local function row(y, label, key)
		local text = string.format("%-7s", label)
		for _, r in ipairs(results) do text = text .. string.format("%5d", math.floor(r[key] + 0.5)) end
		line(y, text)
	end
	row(55, "DRAW", "draws")
	row(73, "EXTRA", "extra")
	line(94, "US PER UPDATE", true)
	for i, key in ipairs(times) do row(96 + i * 16, key:upper(), key) end
	row(208, "EXTRA", "mid")
	line(231, "EXTRA IN TOTAL", true)
	line(254, "TAKE A SCREENSHOT")
	self.draw_list = list
	self.renderer:frame(list, 1)
	self.redraw = false
	if sys.get_config_int("mappy.profile_exit", 0) == 1 then
		for i, r in ipairs(results) do
			io.write(string.format("D060 %d %d %s %d %d %.3f %.3f %.3f %.3f %.3f %.3f %.3f\n",
				scale, hz, labels[i], r.draws, r.extra, r.actors, r.doors, r.geo, r.stream, r.send, r.total, r.mid))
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
	fresh, meter.total = false, nil
	game.update(self, 1 / hz)
	tick = tick + 1
	if tick > 2 * hz and meter.total then
		stats.draws = stats.draws + 1
		for _, key in ipairs(times) do stats[key] = stats[key] + meter[key] end
		if not fresh then
			stats.extra = stats.extra + 1
			stats.mid = stats.mid + meter.total
		end
	end
	if tick == 14 * hz then
		local us = 1e6 / (12 * hz)
		for _, key in ipairs(times) do stats[key] = stats[key] * us end
		stats.mid = stats.mid * us
		if index == #rounds then report(self) else start(self) end
	end
end

function on_input() return true end
