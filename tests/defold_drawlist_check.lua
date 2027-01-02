-- The check of tests/check_defold_drawlist.py, run by luajit: ROOT.
-- defold/main/drawlist_renderer.lua sends the engine only what changed since the last picture. Here
-- the engine is a stand-in that keeps the meshes, and after every picture the mesh of the renderer
-- that has drawn all of them must equal the mesh of a new renderer that draws just this one.

local root = arg[1]
package.path = root .. "/defold/?.lua;" .. package.path

local meshes, writes, sends -- what the renderer now drawing works on
function hash(s) return s end
vmath = { vector4 = function(...) return { ... } end }
vmath.vector3 = vmath.vector4
factory = { create = function(layer, pos) return { layer = layer, pos = pos } end }
msg = {
	url = function(_, id) return id end,
	post = function(id, message)
		assert((id.layer == "#meowky" or id.layer == "#ghost") and (message == "enable" or message == "disable"))
		id.disabled = message == "disable"
		writes = writes + 1
	end,
}
model = {
	play_anim = function(url, name, mode, opt)
		assert(mode == go.PLAYBACK_ONCE_FORWARD and opt.playback_rate == 0)
		if url == "player" or url == "goro" then
			meshes[url] = meshes[url] or {}
			url = meshes[url]
		else
			assert(url.layer == "#meowky" or url.layer == "#ghost")
		end
		url.name, url.cursor = name, opt.offset
		writes = writes + 1
	end,
}
go = {
	PLAYBACK_ONCE_FORWARD = 1,
	get = function(url) return url end,
	set = function(url, property, value)
		if url == "player" or url == "goro" then url = assert(meshes[url]) end
		if url == "gosenzo" then
			meshes[url] = meshes[url] or {}
			url = meshes[url]
		end
		if type(url) == "table" then
			url[property] = value
			writes = writes + 1
		end
	end,
	set_position = function(pos, id) id.pos = pos end,
	set_scale = function(scale, id) id.scale = scale end,
}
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
local URLS = { main = "main", actors = "actors", player = "player",
	after_player = "after_player", goro = "goro", after_goro = "after_goro", after_meowky = "after_meowky",
	gosenzo = "gosenzo", after_gosenzo = "after_gosenzo",
	neon = "neon", overlay = "overlay", rects = "rects" }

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
	assert(not next(renderer.missing), what .. ": missing image " .. tostring(next(renderer.missing)))
	local player_visible = Renderer.shown.player
	local goro_visible, goro_first = Renderer.shown.goro, Renderer.shown.goro_first
	local cats_visible, cats_first = Renderer.shown.meowky, Renderer.shown.meowky_first
	local coin_visible, coin_first = Renderer.shown.gosenzo, Renderer.shown.gosenzo_first
	local fresh, own = Renderer.new(URLS), {}
	new_writes = new_writes + draw(fresh, own, list)
	assert(player_visible == Renderer.shown.player, what .. ": player visibility")
	assert(goro_visible == Renderer.shown.goro and goro_first == Renderer.shown.goro_first, what .. ": Goro order")
	assert(cats_visible == Renderer.shown.meowky and cats_first == Renderer.shown.meowky_first, what .. ": Meowky order")
	assert(coin_visible == Renderer.shown.gosenzo and coin_first == Renderer.shown.gosenzo_first, what .. ": Gosenzo order")
	if coin_visible then
		for _, key in ipairs({ "placement", "rotation_cs" }) do
			assert(table.concat(kept.gosenzo[key], " ") == table.concat(own.gosenzo[key], " "), what .. ": coin " .. key)
		end
	end
	assert(renderer.meowkies.used == fresh.meowkies.used)
	for i, rig in ipairs(renderer.meowkies) do
		local a = rig.url
		if i > renderer.meowkies.used then
			assert(a.disabled, what .. ": stale Meowky")
		else
			local b = fresh.meowkies[i].url
			assert(not a.disabled and a.name == b.name and a.cursor == b.cursor, what .. ": Meowky pose")
			assert(table.concat(a.placement, " ") == table.concat(b.placement, " "), what .. ": Meowky placement")
		end
	end
	for _, id in ipairs({ "player", "goro" }) do
		if Renderer.shown[id] then
			local a, b = kept[id], own[id]
			assert(a.name == b.name and a.cursor == b.cursor, what .. ": " .. id .. " pose")
			assert(table.concat(a.placement, " ") == table.concat(b.placement, " "), what .. ": " .. id .. " placement")
		end
	end
	for name, batch in pairs(renderer.batches) do
		assert(batch.count == fresh.batches[name].count, what .. ": number of quads")
		assert(visible(kept[name], batch.count) == visible(own[name], batch.count), what .. ": mesh " .. name)
	end
	for key, pool in pairs(renderer.door_pools) do
		local other = fresh.door_pools[key]
		assert(pool.used == other.used, what .. ": door count")
		for i, item in ipairs(pool) do
			if i <= pool.used then
				local ref = other[i].id
				assert(item.id.layer == ref.layer, what .. ": door model")
				for _, field in ipairs({ "pos", "swing" }) do
					for j, v in ipairs(ref[field]) do
						assert(item.id[field][j] == v, what .. ": stale door " .. field)
					end
				end
			else
				assert(item.id.pos[1] < 0, what .. ": unused door still visible")
			end
		end
	end
	for layer, pool in pairs(renderer.labels) do
		local other = fresh.labels[layer]
		assert(pool.used == other.used)
		for i, item in ipairs(pool) do
			local id = item.id
			assert(id.layer == "#" .. layer)
			if i <= pool.used then
				local ref = other[i].id
				assert(id.text == ref.text and id.pos[1] == ref.pos[1] and id.pos[2] == ref.pos[2], what)
				assert(table.concat(id.color) == table.concat(ref.color), what)
			else
				assert(id.text == "", what)
			end
		end
	end
	local layer
	for _, cmd in ipairs(list.sprites) do
		if cmd.image == "ui/mappy_logo" then layer = cmd.curtain and "front" or "back" end
	end
	assert(Renderer.shown.neon == layer, what .. ": neon layer")
	assert(Renderer.shown.rects == (#list.overlay_rects > 0), what .. ": shown.rects")
	local w, s = draw(renderer, kept, list)
	assert(w == 0 and s == 0, what .. ": the same picture again was sent again")
	pictures = pictures + 1
end

-- D007: sample a whole bounce between simulation steps, including its upward rebound.
-- The centre column must move continuously and keep one logical unit of thickness.
local function check_bounce()
	local tr = require("mappy.world.trampoline").Trampoline.new(41, 100, 17)
	local cam = require("mappy.world.camera").new()
	local r, mesh = Renderer.new(URLS), {}
	local function centre(list, fraction)
		draw(r, mesh, list, fraction)
		local y
		local cmd = list.bg_trampolines[1]
		local color = cmd.color
		local flat = cmd.dip == 0 and cmd.previous_dip == nil
		-- At four samples per unit, equal adjacent columns share a quad.
		local runs = r.batches.main.count / 6
		assert((flat and runs == 1) or (not flat and runs > 1 and runs < 68), "merged trampoline strips")
		local pos = mesh.main.position
		assert(pos[1] == 40 and pos[(r.batches.main.count - 6) * 3 + 4] == 57, "trampoline endpoints")
		for i = 0, r.batches.main.count - 1 do
			local c, k = mesh.main.color0, i * 4
			assert(c[k+1] == color.r / 255 and c[k+2] == color.g / 255 and c[k+3] == color.b / 255
				and c[k+4] == 1, "full trampoline colour throughout the bounce")
		end
		for i = 0, r.batches.main.count - 1, 6 do
			local left, right = pos[i * 3 + 1], pos[i * 3 + 4]
			assert(right > left and right * 4 % 1 == 0, "trampoline grid")
			if i > 0 then assert(left == pos[(i - 6) * 3 + 4], "trampoline seam") end
			local top = pos[i * 3 + 2]
			assert(math.abs(pos[i * 3 + 8] - top - 1) < 1e-6, "trampoline thickness")
			if left <= 48.5 and right > 48.5 then y = top end
		end
		return y - 100
	end
	tr:claim(true)
	local last = 0
	for step, expected in ipairs({ 1.75, 4, 5.75, 4, 1.75, 0, -1.75, -4, -1.75, 0 }) do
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
	idle.bg_trampolines[1].torn = true
	draw(r, mesh, idle, 1)
	local pos = mesh.main.position
	assert(r.batches.main.count == 2 * 6 and pos[1] == 40 and pos[4] == 42
		and pos[19] == 55 and pos[22] == 57, "gap in torn strip")
end
check_bounce()

-- D010: omit hatch gaps in world coordinates even when overlays arrive out of order.
local function check_beams()
	local layout = require("mappy.world.mansion_layout")
	local world = require("mappy.world.mansion_world").new()
	local l = layout.make_round_layout(1)
	l.beams = { layout.beam_span(80, 32, 128, true, true) }
	l.overlays = { layout.decor_overlay(96, 80, 7), layout.decor_overlay(56, 80, 7),
		layout.decor_overlay(72, 80, 7, true) }
	local function check(scroll, expected)
		world:camera():set_scroll(scroll)
		local list = dc.frame_draw_list()
		world:emit_draw(list)
		local n = 0
		for _, cmd in ipairs(list.bg_images) do
			if cmd.image == l.beam_image and cmd.frame_index == 1 then
				n = n + 1
				assert(cmd.rel_x == (expected[n][1] - scroll) / 224 and cmd.rel_w == expected[n][2] / 224,
					"beam position and length")
			end
		end
		assert(n == #expected, "visible beam segments")
	end
	world:load(l)
	check(1, { {40, 16}, {64, 32}, {104, 16} })
	check(60, { {64, 32}, {104, 16} })
	l.overlays = {}
	world:load(l)
	check(1, { {40, 80} })
end
check_beams()

-- D028: exercise actual hinge uniforms throughout each display interval.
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
				local u = last + (cmd.swing - last) * f
				local powered = power and (phase == 1 or (phase == 2 and u > 2))
				local key = powered and "d" or "b"
				local pool = r.door_pools[key]
				assert(pool.used == 1 and pool[1].id.layer == "#door_" .. key)
				local id = pool[1].id
				local theta = u * math.pi / 6
				assert(math.abs(id.swing[1] - math.sin(theta)) < 1e-6)
				assert(math.abs(id.swing[2] - math.cos(theta)) < 1e-6)
				assert(id.swing[3] == (right and 1 or -1))
				assert(id.swing[4] == (powered and u == 0 and cmd.closed_color_idx + 1 or 0))
				assert(id.pos[1] == math.floor(cmd.rel_x * 224 + 0.5) + (right and 4 or 20))
				assert(id.pos[2] == math.floor(cmd.rel_y * 288 + 0.5) + 24)
				local other = r.door_pools[powered and "b" or "d"]
				assert(other.used == 0 and (not other[1] or other[1].id.pos[1] < 0))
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
		session = { mode_name = function() end }, sim_accum = 0, controls = require("main.controls").new(),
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

-- Check the atlas cells used for motion and detached score signs.
local function check_sprite_cells()
	local atlas = require "generated.atlas_map"
	local dt = require("mappy.core.constants").kSimStepSec
	local r, mesh, list = Renderer.new(URLS), {}, dc.reusable_draw_list()
	local function cell(name, w, h, i, fraction, moving)
		local cmd = list.sprites[1]
		local sheet = atlas.images[name]
		local cols = sheet.w / w
		local x = sheet.x + i % cols * w
		local y = sheet.y + math.floor(i / cols) * h
		draw(r, mesh, list, fraction)
		local uv = mesh.actors.texcoord0
		assert(uv[1] * atlas.width == x + (cmd.flip_h and w or 0), name .. " left")
		assert(uv[3] * atlas.width == x + (cmd.flip_h and 0 or w), name .. " right")
		assert((1 - uv[2]) * atlas.height == y and (1 - uv[6]) * atlas.height == y + h, name .. " row")
		assert(r.batches.actors.count == 6 and r.interpolating == moving, name .. " refresh")
	end
	local function loop(name, w, h, count, flip)
		local cmd = dc.image_cmd(list)
		list.sprites[1] = cmd
		cmd.image, cmd.frame_w, cmd.flip_h = name, w, flip
		local sheet = atlas.images[name]
		assert(sheet.frames == count and math.abs(sheet.period - count * dt / 2) < 1e-9)
		cmd.motion_sec = 8 * dt
		cell(name, w, h, 15, 0.5, true)
		cell(name, w, h, 16, 1, true)
		cmd.motion_sec = sheet.period
		cell(name, w, h, count - 1, 0.5, true)
		cell(name, w, h, 0, 1, true)
		dc.clear(list)
	end
	loop("sprites/balloon_red", 16, 16, 160, false)
	loop("sprites/balloon_goro", 32, 32, 160, false)
	loop("sprites/microwave", 16, 32, 168, true)
	loop("sprites/bell", 16, 16, 240, false)

	local bell = require("mappy.world.bell").new({ wx = 96, uy = 32 })
	for _ = 1, 11 do bell:step(10, 200) end
	bell:step(94, 44)
	bell:step(94, 44)
	bell:emit_draw(list, require("mappy.world.camera").new())
	assert(bell:state() == "falling")
	cell("sprites/bell", 16, 16, 20, 0, false)
	cell("sprites/bell", 16, 16, 20, 1, false)
	dc.clear(list)
	local score = dc.image_cmd(list)
	score.image, score.frame_index, score.frame_w = "sprites/bell", 2, 16
	assert(not score.motion_sec and not score.motion_held)
	list.sprites[1] = score
	cell("sprites/score_1000", 16, 16, 0, 0.5, false)
	assert(score.image == "sprites/bell" and score.frame_index == 2)

	-- D081: the offscreen grip and loose sign occupy cells 0 and 1.
	-- Reuse the same replay command across a seek in both directions.
	score.image = "sprites/goro"
	for _, frame in ipairs({11, 12, 11}) do
		score.frame_index = frame
		cell("sprites/goro_signs", 16, 16, frame - 11, 0.5, false)
		assert(score.image == "sprites/goro" and score.frame_index == frame)
	end
end
check_sprite_cells()

-- D014: a reused slot must forget crop/flip information, while other pictures
-- and standalone commands stay independent. Clearing twice is common in scenes.
local function check_storage()
	local a, b = dc.reusable_draw_list(), dc.reusable_draw_list()
	local slot = dc.image_cmd(a)
	local layer = a.bg_images
	layer[1] = slot
	for key, value in pairs(slot) do
		slot[key] = type(value) == "boolean" and true or 17
	end
	local other = dc.image_cmd(b)
	other.image = "other"
	assert(dc.image_cmd(a) ~= slot)
	dc.clear(a)
	dc.clear(a)
	assert(a.bg_images == layer and #layer == 0)
	local reused = dc.image_cmd(a)
	assert(reused == slot and other.image == "other")
	for key, value in pairs(dc.image_cmd()) do assert(reused[key] == value, key) end
	local hud = require "mappy.core.hud"
	local color = dc.rgb(14, 28, 42)
	hud.put_grid_text(a.fg_texts, 3, 4, color, "ABC")
	local label = a.fg_texts[1]
	local snapshot = dc.frame_draw_list()
	hud.put_grid_text(snapshot.fg_texts, 3, 4, color, "ABC")
	dc.clear(a)
	hud.put_stage_text(a.fg_texts, 4, 5, color, "∞")
	assert(a.fg_texts[1] == label and label.text == "∞" and label ~= reused)
	assert(snapshot.fg_texts[1].text == "ABC", "repaint must not mutate the captured HUD")
	dc.clear(a)
	local r, mesh = Renderer.new(URLS), {}
	a.fg_texts[1] = dc.text_cmd("LONG TEXT")
	draw(r, mesh, a, 1)
	a.fg_texts[1].text = "∞"
	draw(r, mesh, a, 1)
	local pool = r.labels.fg_text
	assert(pool.used == 1 and pool[1].url.text == "∞")
	for i = 2, #pool do assert(pool[i].url.text == "", "no trailing glyphs") end
end
check_storage()

-- The old 88x8 sheet is a test fixture only. Exercise actual vertex colours,
-- coverage, repeated blink phases, the opening delay and the return to plain floor.
local function check_trap()
	local atlas = require "generated.atlas_map"
	local cam = require("mappy.world.camera").new()
	local trap = require("mappy.world.trap_floor").new({ column = 6, uy = 80 })
	local r, mesh, list = Renderer.new(URLS), {}, dc.reusable_draw_list()
	local sheet = assert(io.read(88 * 8 * 4), "run via tests/check_defold_drawlist.py")
	local function check_frame(frame)
		dc.clear(list)
		trap:emit_draw(list, cam)
		draw(r, mesh, list, 1)
		local batch = r.batches.main
		if frame == nil then
			assert(batch.count == 0)
			return
		end
		local rows = { [47] = {}, [55] = {} }
		for i = 0, batch.count - 1, 6 do
			local p, t, c = i * 3, i * 2, i * 4
			local x = batch.pos[p + 1]
			assert(rows[x] and batch.pos[p + 7] == x + 8)
			assert(batch.uv[t + 1] == atlas.white.x / atlas.width)
			assert(batch.uv[t + 2] == 1 - atlas.white.y / atlas.height)
			local rgba = {}
			for j = 1, 4 do rgba[j] = math.floor(batch.col[c + j] * 255 + 0.5) end
			for y = batch.pos[p + 2], batch.pos[p + 8] - 1 do
				rows[x][y - 96] = string.char(unpack(rgba))
			end
		end
		for y = 0, 7 do
			local start = (y * 88 + frame * 8) * 4 + 1
			for _, panel in pairs(rows) do
				local row = (panel[y] or "\0\0\0\0"):rep(8)
				assert(row == sheet:sub(start, start + 31), "trap colour or coverage at frame " .. frame)
			end
		end
	end
	check_frame(8)
	for step = 1, 32 do
		trap:step()
		check_frame(math.floor(step / 4) % 8)
	end
	trap:redraw()
	check_frame(8)
	trap:open()
	check_frame(10)
	for _ = 1, 180 do trap:step() end
	check_frame(10)
	trap:step()
	check_frame(nil)
end
check_trap()

-- Original no-input cue points, relative to the start of the title. The neon sign
-- stays at the same anchor across the horizontal scroll into STARRING.
local function check_title()
	local atlas = require "generated.atlas_map"
	local sign = atlas.images["ui/neon"]
	assert(not atlas.images["ui/mappy_logo"], "the curtain must not depend on a logo texture")
	local function check_rect(batch, start, x, y, w, h)
		local p = start * 3
		assert(batch.pos[p + 1] == x and batch.pos[p + 2] == y)
		assert(batch.pos[p + 7] == x + w and batch.pos[p + 8] == y + h)
		for i = start, start + 5 do
			local u, v = batch.uv[i * 2 + 1] * atlas.width, (1 - batch.uv[i * 2 + 2]) * atlas.height
			assert(u >= atlas.white.x and u <= atlas.white.x + 1)
			assert(v >= atlas.white.y and v <= atlas.white.y + 1)
			local c = i * 4
			assert(batch.col[c + 1] == 0 and batch.col[c + 2] == 0
				and batch.col[c + 3] == 0 and batch.col[c + 4] == 1)
		end
	end
	local dt = require("mappy.core.constants").kSimStepSec
	local ev = require("mappy.core.control_events").step_events()
	local list, r, mesh = dc.reusable_draw_list(), Renderer.new(URLS), {}
	local function picture(session)
		dc.clear(list)
		session:collect_draw_commands(list)
		draw(r, mesh, list, 1)
		for i, cmd in ipairs(list.sprites) do
			if cmd.image == "ui/mappy_logo" then
				assert(Renderer.shown.neon and math.floor(cmd.rel_x * 224 + 0.5) == 25)
				return math.floor(cmd.rel_y * 288 + 0.5), i == #list.sprites
			end
		end
		assert(not Renderer.shown.neon)
	end
	-- Last step of each hold and the sprite's top edge in the original picture.
	local holds = {
		{401, 64}, {489, 120}, {558, 138}, {641, 184}, {710, 202},
		{794, 250}, {870, 282}, {1116, 32}, {1349, 80},
	}
	for _, skip in ipairs({62, 409, 0}) do
		local ctx = assert(headless_runner.open_session({assets = root .. "/assets"}, 1))
		assert(headless_runner.start_session(ctx))
		local session, anchor, hold = ctx.session, 64, 1
		for step = 1, 1349 do
			session:step(dt, ev)
			local y, last = picture(session)
			if step < 32 then
				assert(not y)
			else
				if step > holds[hold][1] then hold = hold + 1 end
				if step == 871 then anchor = -36
				else anchor = math.min(anchor + 2, holds[hold][2]) end
				assert(y == anchor, "logo at step " .. step)
				-- Recover the unclipped origin from the actual quad and its atlas crop.
				local batch = r.batches.neon
				local mask_vertices = Renderer.shown.neon == "front" and 12 or 0
				if mask_vertices > 0 then
					check_rect(batch, 0, 25, anchor, 176, 32)
					check_rect(batch, 6, 25, anchor + 32, 160, 16)
				end
				if anchor < 278 and anchor + 63 > 34 then
					assert(batch.count == mask_vertices + 6)
					local p, t = mask_vertices * 3, mask_vertices * 2
					local crop = (1 - batch.uv[t + 2]) * atlas.height - sign.y
					assert(batch.pos[p + 1] == -3 and batch.pos[p + 2] - crop == anchor - 9)
				else
					assert(batch.count == mask_vertices)
				end
				if step == 650 then assert(last and Renderer.shown.neon == "front") end
				if step == 1349 then assert(not last and Renderer.shown.neon == "back") end
			end
			if step == skip then
				local key = step == 62 and "start1_pressed" or "p1_door_pressed"
				ev[key] = true
				session:step(dt, ev)
				ev[key] = false
				assert(not session:in_attract_mode() and not picture(session))
				break
			end
		end
	end
end
check_title()

-- D041: preserve layer order, feet and facing while sampling the rig between game steps.
local function check_player()
	local clips = require "generated.mappy_clips"
	local dt = require("mappy.core.constants").kSimStepSec
	local r, mesh = Renderer.new(URLS), {}
	local list = dc.frame_draw_list()
	local score = { image = "sprites/score_1000", rel_x = 0, rel_y = 0 }
	local actor = { image = "sprites/mappy", mappy_act = 2, motion_sec = dt, rel_x = 42 / 224, rel_y = 80 / 288 }
	list.sprites = { score, actor, score }
	draw(r, mesh, list, 0.5)
	assert(Renderer.shown.player and r.batches.actors.count == 6 and r.batches.after_player.count == 6)
	assert(mesh.player.name == clips[2].name and math.abs(mesh.player.cursor - 0.5 / clips[2].ticks) < 1e-8)
	local pos = mesh.player.placement
	assert(pos[1] == 50.5 and pos[2] == 96 and pos[3] == 1 and r.interpolating)
	actor.motion_sec, actor.flip_h = (clips[2].ticks + 1) * dt, true
	draw(r, mesh, list, 1)
	assert(mesh.player.placement[3] == -1 and math.abs(mesh.player.cursor - 1 / clips[2].ticks) < 1e-8)
	-- During camera follow the player stays centered while the feet move.
	actor.walk_prev_x, actor.walk_x, actor.walk_prev_sec = 104, 104, clips[2].ticks * dt
	draw(r, mesh, list, .5)
	assert(mesh.player.placement[1] == 112 and math.abs(mesh.player.cursor - .5 / clips[2].ticks) < 1e-8)
	actor.walk_prev_x, actor.walk_x, actor.walk_prev_sec = nil, nil, nil
	actor.mappy_act, actor.motion_sec, actor.motion_held = 6, 10 * dt, true
	draw(r, mesh, list, 0)
	assert(mesh.player.name == clips[6].name and not r.interpolating)
	assert(draw(r, mesh, list, 1) == 0, "held pose changed")
	assert(mesh.player.placement[2] == 96, "M06 starts at walking height")
	local cat = { image = "sprites/meowky", meowky_act = 1, motion_sec = 0, rel_x = 0, rel_y = 0 }
	local sign = { image = "sprites/goro", frame_index = 11, frame_w = 16, rel_x = 0, rel_y = 0 }
	list.sprites = { score, actor, cat, sign, score }
	draw(r, mesh, list, 1)
	assert(Renderer.shown.meowky_first and r.meowkies.used == 1, "catcher obscures M06")
	assert(r.batches.actors.count == 6 and r.batches.after_meowky.count == 6
		and r.batches.after_player.count == 6, "detached sign behind M06, score in front")
	actor.motion_sec = (clips[6].ticks + 1) * dt
	draw(r, mesh, list, 1)
	assert(mesh.player.cursor > 0.9999 and mesh.player.cursor < 1, "hold the final pose without ending playback")
	assert(mesh.player.placement[2] == 96, "M06 stays on the same floor while seated")
	list.sprites = { score }
	draw(r, mesh, list, 1)
	assert(not Renderer.shown.player and r.batches.after_player.count == 0)
end
check_player()

-- D042: Goro can be under an item, ahead of the player or behind M06.
-- Keep both rig cursors independent and draw the surprise sign only once.
local function check_goro()
	local clips = require "generated.goro_clips"
	local dt = require("mappy.core.constants").kSimStepSec
	local r, mesh, list = Renderer.new(URLS), {}, dc.frame_draw_list()
	local item = { image = "sprites/score_1000", rel_x = 0, rel_y = 0 }
	local player = { image = "sprites/mappy", mappy_act = 1, motion_sec = 0, rel_x = 0, rel_y = 0 }
	local goro = { image = "sprites/goro", goro_act = 1, motion_sec = dt, rel_x = 40/224, rel_y = 32/288 }
	list.sprites = { goro, item, player }
	draw(r, mesh, list, 1)
	assert(Renderer.shown.goro_first and r.batches.after_goro.count == 6 and r.batches.actors.count == 0)
	assert(mesh.goro.name == clips[1].name and mesh.goro.placement[2] == 48)
	list.sprites = { player, item, goro, item }
	goro.goro_act, goro.goro_right = 2, true
	draw(r, mesh, list, 0.5)
	assert(not Renderer.shown.goro_first and r.batches.after_player.count == 6 and r.batches.after_goro.count == 6)
	assert(mesh.goro.placement[3] == -1 and math.abs(mesh.goro.cursor - 0.5 / clips[2].ticks) < 1e-8)
	assert(mesh.player.cursor == 0)
	goro.motion_rate = 1.5
	draw(r, mesh, list, 0.5)
	assert(math.abs(mesh.goro.cursor - 0.25 / clips[2].ticks) < 1e-8)
	goro.motion_rate = nil
	goro.goro_act, goro.frame_index, goro.motion_held = 5, 9, true
	draw(r, mesh, list, 1)
	assert(not Renderer.shown.goro and r.batches.after_player.count == 12 and r.batches.after_goro.count == 0)
	goro.frame_index, player.mappy_act = 6, 6
	draw(r, mesh, list, 1)
	assert(Renderer.shown.goro_first and mesh.goro.name == clips[5].name and r.batches.after_player.count == 12)
	-- D046: a held G03 at the end of its eighth loop must wrap both on
	-- a direct seek (play_anim offset) and when updating a running clip.
	local boundary = 8 * clips[3].ticks * dt - 1e-14
	goro.goro_act, goro.frame_index, goro.goro_right = 3, 5, false
	goro.motion_sec = boundary
	draw(r, mesh, list, 1)
	assert(mesh.goro.name == clips[3].name and mesh.goro.cursor == 0, "G03 seek at loop boundary")
	goro.motion_sec = boundary - dt
	draw(r, mesh, list, 1)
	assert(math.abs(mesh.goro.cursor - (1 - 1 / clips[3].ticks)) < 1e-8)
	goro.motion_sec = boundary
	draw(r, mesh, list, 0.5)
	assert(mesh.goro.cursor == 0, "G03 wrap during capture")
	local sign = {image = "sprites/goro", goro_sign = true, frame_index = 11, frame_w = 16, rel_x = 0, rel_y = 0}
	list.sprites = { sign, goro }
	goro.goro_act, goro.goro_right, goro.motion_sec = 6, false, (clips[6].ticks + 2) * dt
	draw(r, mesh, list, 0)
	assert(Renderer.shown.goro and not Renderer.shown.player and not r.interpolating)
	assert(mesh.goro.placement[3] == 1 and math.abs(mesh.goro.cursor - 2 / clips[6].ticks) < 1e-8)
	assert(r.batches.actors.count == 0 and r.batches.after_goro.count == 0, "duplicate G06 sign")
end
check_goro()

-- D112: the shadows trail the run on the same floor, each one older and fainter, and go out
-- with the light. They need no more than the command.
local function check_ghosts()
	for _, right in ipairs { true, false } do
		local r, mesh, list = Renderer.new(URLS), {}, dc.frame_draw_list()
		local dir = right and 1 or -1
		local run = { image = "fx/run", rel_x = 100/224, rel_y = 224/288, flip_h = right, motion_sec = 0.3,
			run_px = 60, walk_x = 100, run_pose_sec = 1.0 }
		list.sprites = { run }
		draw(r, mesh, list)
		assert(Renderer.shown.ghosts and r.ghosts.used == 4 and r.batches.actors.count > 0 and r.interpolating)
		for i, rig in ipairs(r.ghosts) do
			local place = rig.url.placement
			assert(place[2] == 240 and place[3] == -dir and (place[1] - 108) * dir < 0)
			if i > 1 then
				local nearer = r.ghosts[i-1].url
				assert((place[1] - nearer.placement[1]) * dir < 0 and rig.url.ghost[4] < nearer.ghost[4])
				assert(rig.url.pos[3] < nearer.pos[3])
			end
		end
		run.run_left_sec = 0.3
		local strong = r.ghosts[1].url.ghost[4]
		draw(r, mesh, list)
		assert(r.ghosts[1].url.ghost[4] < strong)
		run.run_left_sec = 1.0
		draw(r, mesh, list)
		assert(not Renderer.shown.ghosts and r.ghosts.used == 0 and r.ghosts[1].url.disabled)
		list.sprites = {}
		draw(r, mesh, list)
		assert(not Renderer.shown.ghosts)
	end
end

-- D114: the leaf goes with Mappy and stops with the game. A cat that thinks blinks, with its light
-- behind everybody and its sparks in front.
local function check_clover()
	local r, mesh, list = Renderer.new(URLS), {}, dc.frame_draw_list()
	local leaf = { image = "fx/clover", rel_x = 100/224, rel_y = 224/288, motion_sec = 0.5, walk_x = 100, walk_prev_x = 98 }
	list.sprites = { leaf }
	local function left_edge(fraction)
		draw(r, mesh, list, fraction)
		return r.batches.actors.pos[1]
	end
	local whole = left_edge(1)
	assert(r.batches.actors.count == 12 and r.interpolating and math.abs(whole - left_edge(0.5) - 1) < 1e-6)
	leaf.motion_held, leaf.walk_prev_x = true, nil
	assert(left_edge(0.5) == whole and not r.interpolating)
	leaf.motion_sec = 1.6
	draw(r, mesh, list)
	assert(r.batches.actors.count == 0)

	for _, kind in ipairs { "meowky", "goro" } do
		local cat = { image = "sprites/" .. kind, frame_index = 0, rel_x = 100/224, rel_y = 224/288, motion_sec = 0,
			motion_held = true, charm_sec = 0.05, thinking = true }
		cat[kind .. "_act"] = kind == "goro" and 2 or 1
		list.sprites = { cat }
		for sec, seen in pairs { [0.05] = true, [0.15] = false, [0.25] = true } do
			cat.charm_sec = sec
			draw(r, mesh, list)
			local front = r.batches[seen and "after_" .. kind or "actors"]
			assert(Renderer.shown[kind] == seen and r.interpolating)
			assert(front.count == (seen and 48 or 54) and r.batches.actors.count == (seen and 6 or 54))
		end
		cat.thinking, cat.charm_sec, cat.charm_left_sec = false, 1.15, 0.5
		draw(r, mesh, list)
		assert(Renderer.shown[kind] and r.batches.actors.pos)
		for i = 4, 24, 4 do assert(r.batches.actors.col[i] == 0) end
	end
end
check_clover()

-- D047: all seven regular cats plus two HURRY arrivals can share a
-- screen. Stacking them must preserve independent poses and draw order.
local function check_meowkies()
	local clips = require "generated.meowky_clips"
	local dt = require("mappy.core.constants").kSimStepSec
	local r, mesh, list = Renderer.new(URLS), {}, dc.frame_draw_list()
	local player = { image = "sprites/mappy", mappy_act = 1, motion_sec = 0, rel_x = 0, rel_y = 0 }
	local score = { image = "sprites/score_1000", rel_x = 0, rel_y = 0 }
	list.sprites[1] = player
	for i = 1, 9 do
		list.sprites[i+1] = { image = "sprites/meowky", meowky_act = (i-1)%4 + 1,
			rel_x = 40/224, rel_y = 32/288, motion_sec = i*dt, meowky_right = i%2 == 0 }
	end
	list.sprites[11] = score
	draw(r, mesh, list, 0.5)
	local pool = r.meowkies
	assert(pool.used == 9 and not Renderer.shown.meowky_first and r.batches.after_meowky.count == 6)
	for i, rig in ipairs(pool) do
		local actor, cmd = rig.url, list.sprites[i+1]
		local clip = clips[cmd.meowky_act]
		assert(actor.name == clip.name and math.abs(actor.cursor - (i-0.5)/clip.ticks) < 1e-8)
		assert(actor.placement[3] == (cmd.meowky_right and -1 or 1))
		if i > 1 then assert(actor.pos[3] > pool[i-1].url.pos[3]) end
	end
	local hit = list.sprites[5]
	hit.meowky_floor_offset, hit.motion_held = -1, true
	player.mappy_act = 6
	list.sprites = { player, hit, score }
	check(r, mesh, list, "Meowky behind M06")
	assert(Renderer.shown.meowky_first and pool.used == 1 and pool[1].url.placement[2] == 47)
	assert(r.batches.after_player.count == 6 and r.batches.after_meowky.count == 0)
	for _, dark in ipairs({9, 10}) do
		hit.frame_index = dark
		check(r, mesh, list, "Meowky blink")
		assert(not Renderer.shown.meowky and pool.used == 0)
	end
	hit.frame_index = 6
	list.sprites = { hit }
	check(r, mesh, list, "Meowky returns")
	assert(#pool == 9 and pool.used == 1 and not pool[1].url.disabled and not r.interpolating)
end
check_ghosts()
check_meowkies()

-- D058: render both routes through each roof, including the window with a floor.
local function check_roof_entry(round, kind, wave)
	local scene = require("mappy.scenes.play_scene").new()
	scene:start_new_game(20000, round)
	scene:enter_active_play()
	local world, dt = scene:world(), require("mappy.core.constants").kSimStepSec
	local cam, timer = world:camera(), world:chimney_timer()
	cam:lock_unclamped(116)
	local idx = world:spawn_live_cat(kind, kind == "goro" and "patrol" or "chaser", 167.5, 208, 1)
	local cat, ctx = world:cats()[idx + 1], world:make_cat_ctx(dt, 0, 0, 55)
	ctx.chimney_timer = timer
	local r, mesh, list = Renderer.new(URLS), {}, dc.reusable_draw_list()
	local function picture()
		dc.clear(list)
		cat:emit_draw(list, cam)
		assert(#list.sprites == 1, "missing replay sprite")
		draw(r, mesh, list, 1)
		if not Renderer.shown[kind] then return nil end
		return (kind == "goro" and mesh.goro or r.meowkies[1].url).placement[1]
	end
	assert(picture())
	if wave then
		cat:sweep_by_microwave(1, 1.25 / require("mappy.core.constants").kSimStepSec)
		cat:enter_chimney_wait(0, timer)
		assert(not picture(), "cat visible while queued")
		for _ = 1, 150 do
			timer:advance(dt)
			cat:step_live_physics(dt, ctx)
			if cat:state() ~= "chimney_wait" then break end
		end
		assert(cat:state() == "shaft_fall" and cat:uy() < 24)
	else
		cat:begin_shaft_fall(13, 255)
		cat:step_live_physics(dt, ctx)
		assert(cat:uy() < 36)
	end
	for _ = 1, 60 do
		local x = picture()
		if cat:uy() < 24 then
			assert(not x, "cat above roof")
		else
			assert(x == cam:world_to_screen_x(228), "off center inside roof")
		end
		if cat:uy() >= 62 or (round == 8 and cat:uy() >= 48) then
			cam:unlock()
			cam:set_scroll(1)
			assert(picture() == cam:world_to_screen_x(228), "left camera limit")
			dc.clear(list)
			local cmd = dc.image_cmd(list)
			assert(not cmd.roof_hidden and not cmd.roof_offset_x, "stale roof alignment")
			return
		end
		cat:step_live_physics(dt, ctx)
	end
	error("cat failed to enter")
end
for _, round in ipairs({1, 4, 8, 12}) do
	for _, kind in ipairs({"meowky", "goro"}) do
		check_roof_entry(round, kind, true)
		check_roof_entry(round, kind, false)
	end
end

-- D054–D056: sample placement and clip together, including loop boundaries.
local function check_planted_walk(kind, act, pace, distances)
	local dt = require("mappy.core.constants").kSimStepSec
	local ticks = require("generated." .. kind .. "_clips")[act].ticks
	local r, mesh, list = Renderer.new(URLS), {}, dc.frame_draw_list()
	local cmd = { image = "sprites/" .. kind, rel_y = 176/288 }
	cmd[kind .. "_act"] = act
	list.sprites[1] = cmd
	for _, dir in ipairs({-1, 1}) do
		for _, distance in ipairs(distances) do
			local x0 = 185.375
			local x1 = x0 + dir * distance
			cmd.rel_x = math.floor(x1)/224
			cmd.walk_x = x1
			if kind == "mappy" then
				cmd.flip_h, cmd.walk_prev_x = dir == 1, x0
			else
				cmd[kind .. "_right"] = dir == 1
			end
			cmd.walk_prev_sec, cmd.motion_sec = 95*dt, (95 + distance/pace)*dt
			for _, held in ipairs({false, true}) do
				cmd.motion_held = held
				for _, fraction in ipairs({0, .25, .5, .75, 1}) do
					draw(r, mesh, list, fraction)
					local actor = kind == "mappy" and mesh.player or kind == "goro" and mesh.goro or r.meowkies[1].url
					local travel = (held and 1 or fraction) * distance
					assert(math.abs(actor.placement[1] - (x0 + 8 + dir*travel)) < 1e-8)
					local cursor = ((95 + travel/pace) / ticks) % 1
					assert(math.abs(actor.cursor - cursor) < 1e-8)
				end
			end
		end
	end
end
check_planted_walk("meowky", 1, .875, {0, .875, 1.0625, 1.375})
check_planted_walk("goro", 2, 1, {0, 1, 1.3125, 1.5})
check_planted_walk("mappy", 2, 1, {0, .375, 1, 1.125, 1.1875, 1.375})

-- D048: Act Lab key angles and intermediate poses at the same picture position.
local function check_gosenzo()
	local dt = require("mappy.core.constants").kSimStepSec
	local r, mesh, list = Renderer.new(URLS), {}, dc.frame_draw_list()
	local score = { image = "sprites/score_1000", rel_x = 0, rel_y = 0 }
	local coin = { image = "sprites/gosenzo", gosenzo_act = 1, rel_x = 36/224, rel_y = 80/288 }
	list.sprites = { score, coin, score }
	local function angle(tick, fraction, turn, roll)
		coin.motion_sec = tick * dt
		draw(r, mesh, list, fraction)
		local cs = mesh.gosenzo.rotation_cs
		local a, b = math.rad(turn), math.rad(roll)
		for i, want in ipairs({ math.cos(a), math.sin(a), math.cos(b), math.sin(b) }) do
			assert(math.abs(cs[i] - want) < 1e-7, "Gosenzo rotation " .. i)
		end
	end
	for i, degrees in ipairs({0, 60, 90, 120, 180, 240, 270, 300, 360}) do
		angle((i-1)*2, 1, -degrees, 0)
	end
	local p = mesh.gosenzo.placement
	assert(p[1] == 44 and p[2] == 88 and p[3] == 1 and r.interpolating)
	assert(r.batches.actors.count == 6 and r.batches.after_gosenzo.count == 6)
	coin.gosenzo_right = true
	angle(2, 0.5, 33.75 + 15 * math.sin(math.rad(67.5)), 0)
	assert(mesh.gosenzo.placement[3] == -1)
	coin.gosenzo_act = 2
	angle(0, 1, -60, -90)
	angle(4, 1, -90, -90)
	coin.motion_held = true
	angle(4, 0.25, -90, -90)
	assert(not r.interpolating and draw(r, mesh, list) == 0)
	coin.gosenzo_act = 3
	angle(0, 1, 0, -45)
	coin.gosenzo_right = false
	angle(0, 1, 0, 45)
	local player = { image = "sprites/mappy", mappy_act = 6, motion_sec = 0, rel_x = 0, rel_y = 0 }
	list.sprites = { player, coin, score }
	check(r, mesh, list, "Gosenzo behind M06")
	assert(Renderer.shown.gosenzo_first and r.batches.after_player.count == 6 and r.batches.after_gosenzo.count == 0)
	list.sprites = {}
	check(r, mesh, list, "No coin")
	assert(not Renderer.shown.gosenzo)
end
check_gosenzo()

-- D061: the selected mesh spans adjacent image and text lists. A hidden
-- model must not split it, and a still pass must not cancel a moving door.
local function check_pass_order()
	local r, mesh, list = Renderer.new(URLS), {}, dc.frame_draw_list()
	local shown = Renderer.shown
	local door = dc.door_cmd()
	door.previous_swing, door.swing = 0, 1
	local score = { image = "sprites/score_1000", rel_x = 0, rel_y = 0 }
	local player = { image = "sprites/mappy", mappy_act = 1, motion_sec = 0, motion_held = true,
		rel_x = 0, rel_y = 0 }
	local hidden = { image = "sprites/goro", goro_act = 5, frame_index = 9 }
	-- The line glyph shares the active mesh. Other glyphs use labels.
	list.bg_doors[1], list.bg_texts[1] = door, dc.text_cmd("─")
	list.hud_images = { score, player }
	list.sprites = { hidden, score }
	list.fg_images[1], list.fg_texts[1] = score, dc.text_cmd("─")
	list.overlay_rects[1] = dc.rect_cmd()
	list.overlay_images[1], list.overlay_texts[1] = score, dc.text_cmd("─")
	draw(r, mesh, list, 0.5)
	local b = r.batches
	assert(shown.player and not shown.goro and shown.rects and r.interpolating)
	assert(b.main.count == 6 and b.actors.count == 6 and b.after_goro.count == 0)
	assert(b.after_player.count == 18 and b.overlay.count == 12)
	door.previous_swing = nil
	draw(r, mesh, list, 1)
	assert(not r.interpolating, "hidden and held models must not request a refresh")
	draw(r, mesh, {}, 1)
	assert(Renderer.shown == shown and not shown.player and not shown.rects)
	for _, batch in pairs(b) do assert(batch.count == 0) end
end
check_pass_order()

local PauseMenu = require("mappy.app.pause_menu").PauseMenu
local renderer, kept = Renderer.new(URLS), {}
local list = dc.reusable_draw_list()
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
			dc.clear(list)
			ctx.session:collect_draw_commands(list)
			if step % 100 >= 90 then
				local menu = PauseMenu.new()
				menu:open(ctx.session:can_end_game())
				menu:append_draw_commands(list)
			end
			check(renderer, kept, list, string.format("round %d %s step %d", run.round, run.scene or "start", step))
		end
	end
end
renderer:send_again()
local _, sent = draw(renderer, kept, dc.frame_draw_list())
local batches = 0
for _ in pairs(renderer.batches) do batches = batches + 1 end
assert(sent == batches, "send_again sends all meshes")
assert(all_writes < new_writes / 3, "far fewer values are written than drawing everything anew")
print(string.format("ok: %d pictures reach the engine as if drawn anew, with %.0f%% of the writes", pictures,
	100 * all_writes / new_writes))
