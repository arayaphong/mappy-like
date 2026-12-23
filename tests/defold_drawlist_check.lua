-- The check of tests/check_defold_drawlist.py, run by luajit: ROOT.
-- defold/main/drawlist_renderer.lua sends the engine only what changed since the last picture. Here
-- the engine is a stand-in that keeps the meshes, and after every picture the mesh of the renderer
-- that has drawn all of them must equal the mesh of a new renderer that draws just this one.

local root = arg[1]
package.path = root .. "/defold/?.lua;" .. package.path

local meshes, writes, sends -- what the renderer now drawing works on
function hash(s) return s end
vmath = { vector4 = function(...) return { ... } end }
go = { get = function(url) return url end, set = function() end }
buffer = { VALUE_TYPE_FLOAT32 = 1 }
function buffer.create()
	local streams = {}
	for _, name in ipairs({ "position", "texcoord0", "color0" }) do
		local values = {}
		streams[name] = setmetatable({}, { __index = values, __newindex = function(_, i, v)
			writes = writes + 1
			values[i] = v
		end })
	end
	return streams
end
function buffer.get_stream(b, name) return b[name] end
resource = { set_buffer = function(url, b)
	sends = sends + 1
	local copy = {}
	for name, size in pairs({ position = 3, texcoord0 = 2, color0 = 4 }) do
		copy[name] = {}
		for i = 1, 8192 * size do
			if b[name][i] == nil then break end
			copy[name][i] = b[name][i]
		end
	end
	meshes[url] = copy
end }

local Renderer = require "main.drawlist_renderer"
local dc = require "mappy.core.draw_commands"
local headless_runner = require "mappy.app.headless_runner"
local URLS = { main = "main", overlay = "overlay", rects = "rects" }

local function draw(renderer, into, list, fraction)
	meshes, writes, sends = into, 0, 0
	renderer:frame(list, fraction)
	return writes, sends
end

-- The visible quads of a mesh as one string; what lies beyond them must have no area.
local function visible(mesh, count)
	for i = count * 3 + 1, #mesh.position do
		assert(mesh.position[i] == 0, "something is left beyond the last quad")
	end
	return table.concat(mesh.position, " ", 1, count * 3) .. "|" .. table.concat(mesh.texcoord0, " ", 1, count * 2)
		.. "|" .. table.concat(mesh.color0, " ", 1, count * 4)
end

local pictures, all_writes, new_writes = 0, 0, 0
local function check(renderer, kept, list, what)
	all_writes = all_writes + draw(renderer, kept, list)
	local fresh, own = Renderer.new(URLS), {}
	new_writes = new_writes + draw(fresh, own, list)
	for name, batch in pairs(renderer.batches) do
		assert(batch.count == fresh.batches[name].count, what .. ": number of quads")
		assert(visible(kept[name], batch.count) == visible(own[name], batch.count), what .. ": mesh " .. name)
	end
	assert(Renderer.shown.rects == (#list.overlay_rects > 0), what .. ": shown.rects")
	local w, s = draw(renderer, kept, list)
	assert(w == 0 and s == 0, what .. ": the same picture again was sent again")
	pictures = pictures + 1
end

-- D007: sample a whole bounce between simulation steps, including its upward rebound.
-- The centre column must move continuously and keep one pixel of total coverage.
local function check_bounce()
	local tr = require("mappy.world.trampoline").Trampoline.new(41, 100, 17)
	local cam = require("mappy.world.camera").new()
	local r, mesh = Renderer.new(URLS), {}
	local function centre(list, fraction)
		draw(r, mesh, list, fraction)
		local y
		local color = list.bg_trampolines[1].color
		assert(r.batches.main.count == 17 * 6, "one quad per trampoline column")
		for i = 0, r.batches.main.count - 1 do
			local c, k = mesh.main.color0, i * 4
			assert(c[k+1] == color.r / 255 and c[k+2] == color.g / 255 and c[k+3] == color.b / 255
				and c[k+4] == 1, "full trampoline colour throughout the bounce")
		end
		for i = 0, r.batches.main.count - 1, 6 do
			if mesh.main.position[i * 3 + 1] == 48 then
				y = mesh.main.position[i * 3 + 2]
				assert(math.abs(mesh.main.position[i * 3 + 8] - y - 1) < 1e-6, "trampoline thickness")
			end
		end
		return y - 100
	end
	tr:claim(true)
	local last = 0
	for step, expected in ipairs({ 2, 4, 6, 4, 2, 0, -2, -4, -2, 0 }) do
		assert(tr:task_step() == (step == 3), "bounce sound timing")
		local list = dc.frame_draw_list()
		tr:emit_draw(list, cam, true)
		for _, f in ipairs({ 0, 0.125, 0.37, 0.5, 0.875, 1 }) do
			assert(math.abs(centre(list, f) - (last + (expected - last) * f)) < 1e-6,
				"trampoline step " .. step .. " fraction " .. f)
			assert(r.interpolating, "redraw between steps")
		end
		local frozen = dc.frame_draw_list()
		tr:emit_draw(frozen, cam, false)
		assert(centre(frozen, 0.25) == expected and not r.interpolating, "frozen trampoline")
		last = expected
	end
	tr:task_step()
	local idle = dc.frame_draw_list()
	tr:emit_draw(idle, cam, true)
	assert(centre(idle, 0.5) == 0 and not r.interpolating, "idle trampoline")
end
check_bounce()

-- D008: the ordinary and powered leaves use the same full-colour drawing code
-- as D006, sampled at the fractional swing of the current display refresh.
local function check_door(power, right)
	local world = require("mappy.world.mansion_world").new()
	local clock = world:door_timer()
	local door = require("mappy.world.door").Door.new(41, 100, power, right, clock)
	world.doors_[1] = door
	local dt = require("mappy.core.constants").kSimStepSec
	local r, mesh = Renderer.new(URLS), {}
	clock:set_running(true)
	for phase, opening in ipairs({ true, false, true }) do
		if opening then assert(door:open()) else assert(door:close()) end
		for step = 1, 12 do
			local last = door:drawn_swing()
			world:advance_timers(dt)
			door:update(dt)
			local list = dc.frame_draw_list()
			door:emit_draw(list, world:camera())
			local cmd = list.bg_doors[1]
			local moving = last ~= cmd.swing
			assert(moving == (cmd.previous_swing ~= nil), "door motion flag")
			for _, f in ipairs({ 0, 0.25, 0.5, 0.75, 1 }) do
				draw(r, mesh, list, f)
				assert(r.interpolating == moving, "refresh only moving doors")
				local expected = dc.frame_draw_list()
				local leaf = {}
				for k, v in pairs(cmd) do leaf[k] = v end
				leaf.previous_swing, leaf.power_leaf = nil, nil
				leaf.swing = last + (cmd.swing - last) * f
				leaf.is_power = power and (phase == 1 or (phase == 2 and leaf.swing > 2))
				expected.bg_doors[1] = leaf
				local ref, result = Renderer.new(URLS), {}
				draw(ref, result, expected)
				assert(visible(mesh.main, r.batches.main.count) == visible(result.main, ref.batches.main.count),
					"door at fraction " .. f .. " of step " .. step)
			end
		end
	end
end
for _, power in ipairs({ false, true }) do
	check_door(power, false)
	check_door(power, true)
end

-- A display refresh with no simulation step must still redraw a moving line.
-- Exercise the real update loop with a cached picture and no advance of the world.
local function check_refresh()
	local script = setmetatable({}, { __index = _G })
	setfenv(assert(loadfile(root .. "/defold/main/game.script")), script)()
	local step = require("mappy.core.constants").kSimStepSec
	local paused, fractions = false, {}
	local state = {
		session = {}, sim_accum = 0, controls = require("main.controls").new(),
		pause_menu = { is_open = function() return paused end, selected = function() return 0 end,
			handle_input = function() end },
		renderer = { interpolating = true, frame = function(_, _, f) fractions[#fractions + 1] = f end },
		prev_pause = {},
	}
	script.update(state, step / 4)
	script.update(state, step / 2)
	assert(fractions[1] == 0.25 and fractions[2] == 0.75, "use the actual time between steps")
	paused, state.drawn_menu = true, 0
	script.update(state, step)
	assert(#fractions == 2 and state.sim_accum == 0.75 * step, "pause holds the same shape")
end
check_refresh()

local PauseMenu = require("mappy.app.pause_menu").PauseMenu
local renderer, kept = Renderer.new(URLS), {}
-- From the title through how-to and demo; a normal round, a bonus round and a late round. The pause
-- menu opens and closes over some of the pictures.
for _, run in ipairs({ { round = 1, last = 5900 }, { round = 1, scene = "play", last = 1500 },
	{ round = 3, scene = "bonus", last = 1500 }, { round = 8, scene = "play", last = 1500 } }) do
	local ctx = assert(headless_runner.open_session({ assets = root .. "/assets", boot_scenes = "1" }, run.round))
	assert(headless_runner.start_session(ctx, run.scene))
	for step = 0, run.last do
		headless_runner.advance(ctx, step)
		ctx.session:drain_sfx({})
		if step % 5 == 0 then
			local list = dc.frame_draw_list()
			ctx.session:collect_draw_commands(list)
			if step % 100 >= 90 then
				local menu = PauseMenu.new()
				menu:open()
				menu:append_draw_commands(list)
			end
			check(renderer, kept, list, string.format("round %d %s step %d", run.round, run.scene or "start", step))
		end
	end
end
renderer:send_again()
local _, sent = draw(renderer, kept, dc.frame_draw_list())
assert(sent == 2, "send_again sends both meshes")
assert(all_writes < new_writes / 3, "far fewer values are written than drawing everything anew")
print(string.format("ok: %d pictures reach the engine as if drawn anew, with %.0f%% of the writes", pictures,
	100 * all_writes / new_writes))
