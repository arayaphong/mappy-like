-- Images use batched meshes. Defold labels sit between them in draw-list order.
-- Both use the same 224x288 coordinates before the final monitor pass.
local numeric = require "mappy.support.numeric"
local atlas = require "generated.atlas_map"
local mappy_clips = require "generated.mappy_clips"
local goro_clips = require "generated.goro_clips"
local meowky_clips = require "generated.meowky_clips"

local lround = numeric.lround
local REF_W, REF_H = 224, 288
local AW, AH = atlas.width, atlas.height
local SCALE = atlas.render_scale or 1

-- shown.rects: whether the last picture has overlay rectangles; mappy.render_script leaves out
-- their passes otherwise.
local Renderer = { shown = { rects = false } }
Renderer.__index = Renderer

local Batch = {}
Batch.__index = Batch

function Batch.new(mesh_url)
	return setmetatable({ mesh_url = mesh_url, capacity = 0, count = 0, prev_count = 0,
		pos = {}, uv = {}, col = {} }, Batch)
end

-- Brings the first n values of a buffer stream to those of want; has remembers what the stream
-- holds. Every write to a stream is a call into the engine and most quads stay as they were from
-- one picture to the next, so only changed values are written. Returns whether any was.
local function write_changed(stream, has, want, n)
	local changed = false
	for i = 1, n do
		local v = want[i]
		if has[i] ~= v then
			has[i] = v
			stream[i] = v
			changed = true
		end
	end
	return changed
end

-- Puts the quads on the mesh. The buffer grows in powers of two; the unused tail is left as
-- zero-area triangles.
function Batch:upload()
	local n = self.count
	local needed = math.max(6, n)
	if needed > self.capacity then
		local cap = math.max(64, self.capacity)
		while cap < needed do cap = cap * 2 end
		self.capacity = cap
		self.buffer = buffer.create(cap, {
			{ name = hash("position"), type = buffer.VALUE_TYPE_FLOAT32, count = 3 },
			{ name = hash("texcoord0"), type = buffer.VALUE_TYPE_FLOAT32, count = 2 },
			{ name = hash("color0"), type = buffer.VALUE_TYPE_FLOAT32, count = 4 },
		})
		self.streams = {
			pos = buffer.get_stream(self.buffer, "position"),
			uv = buffer.get_stream(self.buffer, "texcoord0"),
			col = buffer.get_stream(self.buffer, "color0"),
		}
		self.has = { pos = {}, uv = {}, col = {} }
		self.resource = go.get(self.mesh_url, "vertices")
		self.prev_count = cap
		self.stale = true
	end
	local pos, streams, has = self.pos, self.streams, self.has
	-- Clear what the last picture left beyond this one.
	local last = math.max(n, self.prev_count) * 3
	for i = n * 3 + 1, last do pos[i] = 0 end
	self.prev_count = n
	local changed = write_changed(streams.pos, has.pos, pos, last)
	changed = write_changed(streams.uv, has.uv, self.uv, n * 2) or changed
	changed = write_changed(streams.col, has.col, self.col, n * 4) or changed
	if changed or self.stale then
		self.stale = false
		resource.set_buffer(self.resource, self.buffer)
	end
end

-- Split the actor mesh around model layers so each scene keeps its sprite order.
function Renderer.new(urls)
	local self = setmetatable({}, Renderer)
	self.batches = { main = Batch.new(urls.main), actors = Batch.new(urls.actors),
		neon = Batch.new(urls.neon), overlay = Batch.new(urls.overlay),
		after_player = Batch.new(urls.after_player), after_goro = Batch.new(urls.after_goro),
		after_meowky = Batch.new(urls.after_meowky), after_gosenzo = Batch.new(urls.after_gosenzo) }
	self.player = { url = urls.player }
	self.goro = { url = urls.goro }
	self.meowkies = { used = 0 }
	self.gosenzo = { url = urls.gosenzo }
	self.door_pools = { b = {}, d = {} }
	self.rects_url = urls.rects
	self.rect_count = -1
	self.cur = self.batches.main
	self.missing = {}
	self.labels = { bg_text = {}, fg_text = {}, overlay_text = {} }
	return self
end

function Renderer:begin()
	for _, batch in pairs(self.batches) do
		batch.count = 0
	end
	self.cur = self.batches.main
end

-- One quad: picture pixels x0..x1, y0..y1; atlas pixels sx, sy, sw, sh; color 0..255 components.
function Renderer:quad(x0, y0, x1, y1, sx, sy, sw, sh, flip_h, flip_v, r, g, b, a)
	local u0, u1 = sx / AW, (sx + sw) / AW
	-- Defold stores textures bottom row first, so v counts up from the bottom of the atlas.
	local v0, v1 = 1 - sy / AH, 1 - (sy + sh) / AH
	if flip_h then u0, u1 = u1, u0 end
	if flip_v then v0, v1 = v1, v0 end
	r, g, b, a = r / 255, g / 255, b / 255, a / 255
	self:raw_quad(x0, y0, x1, y1, u0, v0, u1, v1, r, g, b, a)
end

-- A quad with texture coordinates and color (0..1) already worked out, into the current batch.
function Renderer:raw_quad(x0, y0, x1, y1, u0, v0, u1, v1, r, g, b, a)
	local batch = self.cur
	local pos, uv, col = batch.pos, batch.uv, batch.col
	-- Two triangles, written out: this runs for every quad of every picture, so it makes no tables.
	local n = batch.count
	local p, t, c = n * 3, n * 2, n * 4
	pos[p + 1], pos[p + 2], pos[p + 3] = x0, y0, 0
	pos[p + 4], pos[p + 5], pos[p + 6] = x1, y0, 0
	pos[p + 7], pos[p + 8], pos[p + 9] = x1, y1, 0
	pos[p + 10], pos[p + 11], pos[p + 12] = x0, y0, 0
	pos[p + 13], pos[p + 14], pos[p + 15] = x1, y1, 0
	pos[p + 16], pos[p + 17], pos[p + 18] = x0, y1, 0
	uv[t + 1], uv[t + 2], uv[t + 3], uv[t + 4] = u0, v0, u1, v0
	uv[t + 5], uv[t + 6], uv[t + 7], uv[t + 8] = u1, v1, u0, v0
	uv[t + 9], uv[t + 10], uv[t + 11], uv[t + 12] = u1, v1, u0, v1
	for i = c + 1, c + 24, 4 do
		col[i], col[i + 1], col[i + 2], col[i + 3] = r, g, b, a
	end
	batch.count = n + 6
end

local function warn_once(self, key)
	if not self.missing[key] then
		self.missing[key] = true
		print("drawlist_renderer: nothing to draw for " .. key)
	end
end

-- Keep the original per-panel draw commands for replays. No trap texture is packed.
local constants = require "mappy.core.constants"
local colors = constants.colors
local trap_fill = {
	colors.kGreen, colors.kBlue, colors.kYellow, colors.kRed,
	colors.kBlue, colors.kRed, colors.kGreen, colors.kIceWhite,
}
local black = { r = 0, g = 0, b = 0 }

local function trap_band(self, x, y, w, h, c)
	self:quad(x, y, x + w, y + h, atlas.white.x, atlas.white.y, 1, 1,
		false, false, c.r, c.g, c.b, 255)
end

local function trap_panel(self, cmd)
	local x, y = lround(cmd.rel_x * REF_W), lround(cmd.rel_y * REF_H)
	local frame, w = cmd.frame_index, cmd.frame_w
	if frame == 10 then
		trap_band(self, x, y, w, 8, black)
		return
	end
	local rim, fill = colors.kGreen, trap_fill[frame + 1]
	if frame == 8 then rim, fill = colors.kCyan, colors.kOrange end
	trap_band(self, x, y, w, 1, rim)
	trap_band(self, x, y + 1, w, 3, fill)
	trap_band(self, x, y + 4, w, 1, rim)
end

-- The 224x72 artwork is centred on the old sign's anchor offset (84, 27).
-- Keep its glow inside the stage, behind the heading and above CREDIT.
local function neon_sign(self, cmd, mask)
	Renderer.shown.neon = cmd.curtain and "front" or "back"
	local x, y = lround(cmd.rel_x * REF_W), lround(cmd.rel_y * REF_H)
	local sign = atlas.images["ui/neon"]
	local left, top = x - 28, y - 9
	local first = math.max(34, top)
	local last = math.min(278, top + sign.h)
	if cmd.curtain then
		-- Keep the original silhouette over the cast, even in letter openings.
		-- The descending glow ends at the reveal edge. On return it stops above Mappy.
		if y >= 64 then first = y else last = math.min(last, 90) end
		self:quad(x, y, x + mask.w, y + mask.h, mask.x, mask.y, mask.w, mask.h,
			false, false, 0, 0, 0, 255)
	end
	if first < last then
		self:quad(left, first, left + sign.w, last, sign.x, sign.y + first - top, sign.w, last - first,
			false, false, 255, 255, 255, 255)
	end
end

-- Sample the same simulation interval as doors, including intermediate refreshes.
-- Keep the draw command untouched so seeking and pausing use the same pose.
local function motion_cell(self, img, cmd)
	local t = cmd.motion_sec
	if not cmd.motion_held then
		self.interpolating = true
		t = t + self.motion_offset
	end
	local index = math.floor(t * img.frames / img.period + 0.5) % img.frames
	local cols = img.w / cmd.frame_w
	return index % cols * cmd.frame_w, math.floor(index / cols) * img.frame_h
end

-- Drive the model with the same clock as the simulation. A zero playback
-- rate keeps the exact pose on pause, seeks and repeated display refreshes.
local function pose_model(self, rig, cmd, act, clip, loop, flip, floor_offset)
	local t = cmd.motion_sec
	local walk_offset = 0
	if not cmd.motion_held then
		self.interpolating = true
		if cmd.walk_prev_sec then
			walk_offset = self.motion_offset / constants.kSimStepSec
			t = t + (t - cmd.walk_prev_sec) * walk_offset
		else
			t = t + self.motion_offset * (cmd.motion_rate or 1)
		end
	end
	local cursor = math.max(0, t) / (clip.ticks * constants.kSimStepSec)
	-- Even after modulo, a value just below 1 can round to 1 in Defold
	-- and end playback, exposing the bind pose. Wrap loops, hold one-shots.
	if loop then cursor = cursor % 1 end
	if cursor >= 0.99999 then cursor = loop and 0 or 0.99999 end
	if rig.act ~= act then
		model.play_anim(rig.url, clip.name, go.PLAYBACK_ONCE_FORWARD, { playback_rate = 0, offset = cursor })
		rig.act, rig.cursor = act, cursor
	elseif rig.cursor ~= cursor then
		go.set(rig.url, "cursor", cursor)
		rig.cursor = cursor
	end
	local x = lround(cmd.rel_x * REF_W) + 8
	local y = lround(cmd.rel_y * REF_H) + 16 + floor_offset
	local dir = flip and -1 or 1
	if cmd.walk_prev_x then
		-- M02 can walk across the floor while the camera tracks it.
		x = cmd.walk_x + 8 + (cmd.walk_x - cmd.walk_prev_x) * walk_offset
	elseif cmd.meowky_act == 1 or cmd.goro_act == 2 or cmd.mappy_act == 2 then
		-- Cats and the scripted intro walk in screen space. The authored
		-- direction is left, mirrored for right.
		local speed = cmd.mappy_act and constants.kMappyWalkSpeedPxPerSec
			or cmd.goro_act and constants.kGoroWalkSpeedPxPerSec or constants.kMeowkyWalkSpeedPxPerSec
		local travel = (math.max(0, t) - cmd.motion_sec) * speed
		x = (cmd.walk_x or cmd.rel_x * REF_W) + 8 - dir * travel
	end
	if cmd.roof_offset_x then x = x + cmd.roof_offset_x end
	if rig.x ~= x or rig.y ~= y or rig.dir ~= dir then
		go.set(rig.url, "placement", vmath.vector4(x, y, dir, 0))
		rig.x, rig.y, rig.dir = x, y, dir
	end
end

local function draw_player(self, cmd)
	local act = cmd.mappy_act
	-- The seated M06 clip shares the same ground plane as the walking boots.
	pose_model(self, self.player, cmd, act, mappy_clips[act], act <= 3, cmd.flip_h, 0)
	Renderer.shown.player = true
	self.cur = self.batches.after_player
end

local function draw_goro(self, cmd)
	local act = cmd.goro_act
	-- Use the original visibility steps for recovery, including shorter stuns.
	if act == 5 and cmd.frame_index == 9 then return end
	pose_model(self, self.goro, cmd, act, goro_clips[act], act <= 3 or act == 6, cmd.goro_right, 0)
	local shown = Renderer.shown
	shown.goro = true
	-- During M06, the catcher goes behind the player but signs stay in front.
	local caught = shown.player and self.player.act == 6
	shown.goro_first = not shown.player or caught
	if not caught then self.cur = self.batches.after_goro end
end

-- All visible Meowkies form one run after the items and Goro. Each has
-- its own animation cursor and depth range, even when two cats overlap.
local function draw_meowky(self, cmd)
	if cmd.frame_index == 9 or cmd.frame_index == 10 then return end
	local pool = self.meowkies
	local i = pool.used + 1
	pool.used = i
	local rig = pool[i]
	if not rig then
		local id = factory.create("#meowky", vmath.vector3(0, 0, (i - 1) * 20))
		rig = { url = msg.url(nil, id, "cat") }
		pool[i] = rig
	elseif rig.disabled then
		msg.post(rig.url, "enable")
		rig.disabled = false
	end
	local act = cmd.meowky_act
	pose_model(self, rig, cmd, act, meowky_clips[act], act <= 2, cmd.meowky_right, cmd.meowky_floor_offset or 0)
	local shown = Renderer.shown
	shown.meowky = true
	shown.meowky_first = shown.player and self.player.act == 6
	if not shown.meowky_first then self.cur = self.batches.after_meowky end
end

-- Act Lab: a full spin takes 16 steps, with the two faces upright. The
-- airborne coin turns on its side and rocks between 60 and 90 degrees.
local function draw_gosenzo(self, cmd)
	local coin, act = self.gosenzo, cmd.gosenzo_act
	local dir = cmd.gosenzo_right and -1 or 1
	local x, y = lround(cmd.rel_x * REF_W) + 8, lround(cmd.rel_y * REF_H) + 8
	if coin.x ~= x or coin.y ~= y or coin.dir ~= dir then
		go.set(coin.url, "placement", vmath.vector4(x, y, dir, 0))
		coin.x, coin.y, coin.dir = x, y, dir
	end
	local turn, roll = 0, 0
	if act == 3 then
		roll = dir * math.pi / 4
	else
		local t = cmd.motion_sec
		if not cmd.motion_held then
			self.interpolating = true
			t = t + self.motion_offset
		end
		local phase = math.max(0, t) * math.pi / (8 * constants.kSimStepSec)
		if act == 1 then
			turn = -dir * (phase + math.pi / 12 * math.sin(2 * phase))
		else
			turn = dir * math.pi / 12 * (5 - math.cos(2 * phase))
			roll = dir * math.pi / 2
		end
	end
	if coin.turn ~= turn or coin.roll ~= roll then
		go.set(coin.url, "rotation_cs", vmath.vector4(math.cos(turn), math.sin(turn), math.cos(roll), math.sin(roll)))
		coin.turn, coin.roll = turn, roll
	end
	local shown = Renderer.shown
	shown.gosenzo = true
	shown.gosenzo_first = shown.player and self.player.act == 6
	if not shown.gosenzo_first then self.cur = self.batches.after_gosenzo end
end

-- The catcher stops on top of Mappy for the first part of M06. Keep the
-- reaction visible without changing the simulation or the order of signs.
local catchers = { ["sprites/goro"] = true, ["sprites/meowky"] = true, ["sprites/gosenzo"] = true }

function Renderer:images(cmds)
	for _, cmd in ipairs(cmds) do
		local img = atlas.images[cmd.image]
		if cmd.roof_hidden then
			-- Waiting for release or still above the roof.
		elseif cmd.mappy_act then
			draw_player(self, cmd)
		elseif cmd.goro_act then
			draw_goro(self, cmd)
		elseif cmd.meowky_act then
			draw_meowky(self, cmd)
		elseif cmd.gosenzo_act then
			draw_gosenzo(self, cmd)
		elseif cmd.goro_sign then
			-- G06 already carries this placard. Keep the raw command for replays.
		elseif cmd.image == "ui/mappy_logo" then
			local previous = self.cur
			self.cur = self.batches.neon
			neon_sign(self, cmd, img)
			self.cur = previous
		elseif cmd.image == "house/trap_floor" then
			trap_panel(self, cmd)
		elseif not img then
			warn_once(self, "image " .. tostring(cmd.image))
		else
			local frame_w = cmd.frame_w or 0
			local src_y = cmd.src_y or 0
			local src_w = (frame_w > 0) and frame_w or img.w
			local src_h = ((cmd.src_h or 0) > 0) and cmd.src_h or (img.h - src_y)
			local src_x = (frame_w > 0) and ((cmd.frame_index or 0) * frame_w) or 0
			if img.frames then
				if cmd.image == "sprites/bell" and cmd.frame_index == 2 then
					-- The score used to share the bell strip. It never swings.
					img = atlas.images["sprites/score_1000"]
					src_x, src_h = 0, img.h
				else
					src_x, src_y = motion_cell(self, img, cmd)
					src_h = img.frame_h
				end
			end
			local rel_w = ((cmd.rel_w or 0) > 0) and cmd.rel_w or (src_w / REF_W)
			local rel_h = ((cmd.rel_h or 0) > 0) and cmd.rel_h or (src_h / REF_H)
			local x0 = lround(cmd.rel_x * REF_W)
			local y0 = lround(cmd.rel_y * REF_H)
			local x1 = lround((cmd.rel_x + rel_w) * REF_W)
			local y1 = lround((cmd.rel_y + rel_h) * REF_H)
			local layer = self.cur
			if layer == self.batches.after_player and self.player.act == 6 and catchers[cmd.image] then
				self.cur = Renderer.shown.meowky and self.batches.after_meowky
					or Renderer.shown.goro and self.batches.after_goro or self.batches.actors
			end
			self:quad(x0, y0, x1, y1, img.x + src_x, img.y + src_y, src_w, src_h,
				cmd.flip_h, cmd.flip_v, 255, 255, 255, 255)
			self.cur = layer
		end
	end
end

-- Keep Defold labels for reuse. The draw list specifies 8-pixel cells even
-- for symbols whose advance in the typeface differs from the digits.
local function put_label(pool, layer, ch, x, y, c)
	local i = pool.used + 1
	pool.used = i
	local item = pool[i]
	if not item then
		local id = factory.create("#" .. layer)
		item = { id = id, url = msg.url(nil, id, "glyph") }
		pool[i] = item
	end
	if item.ch ~= ch then
		go.set(item.url, "text", ch)
		item.ch = ch
	end
	if item.x ~= x or item.y ~= y then
		go.set_position(vmath.vector3(x + 4, REF_H - y - 4, 0), item.id)
		item.x, item.y = x, y
	end
	if item.r ~= c.r or item.g ~= c.g or item.b ~= c.b then
		go.set(item.url, "color", vmath.vector4(c.r/255, c.g/255, c.b/255, 1))
		item.r, item.g, item.b = c.r, c.g, c.b
	end
end

-- Motion can redraw the same labels between simulation steps. Share the iterator
-- instead of allocating a new gmatch closure for each string on every refresh.
local function next_glyph(text, pos)
	local first, last = text:find("[^\128-\191][\128-\191]*", pos + 1)
	if first then return last, text:sub(first, last) end
end

function Renderer:texts(layer, cmds)
	local pool = self.labels[layer]
	local previous = pool.used or 0
	pool.used = 0
	for _, cmd in ipairs(cmds) do
		local x, y = lround(cmd.rel_x * REF_W), lround(cmd.rel_y * REF_H)
		for _, ch in next_glyph, cmd.text, 0 do
			if ch == "─" then
				-- Keep adjacent header rules continuous across label cells.
				local c, w = cmd.color, atlas.white
				self:quad(x, y+3, x+8, y+4, w.x, w.y, 1, 1, false, false, c.r, c.g, c.b, 255)
			elseif ch ~= " " then
				put_label(pool, layer, ch, x, y, cmd.color)
			end
			x = x + 8
		end
	end
	for i = pool.used + 1, previous do
		go.set(pool[i].url, "text", "")
		pool[i].ch = nil
	end
end

-- Reuse one model per visible door, with separate pools for ordinary and power doors.
-- Each model includes the stationary frame. The shader rotates only its leaf and hardware.
function Renderer:doors(cmds, fraction)
	for _, pool in pairs(self.door_pools) do pool.used = 0 end
	for _, cmd in ipairs(cmds) do
		local u = cmd.swing
		if cmd.previous_swing then
			self.interpolating = true
			u = cmd.previous_swing + (u - cmd.previous_swing) * fraction
		end
		local key = (cmd.is_power or (cmd.power_leaf and u > 2)) and "d" or "b"
		local pool = self.door_pools[key]
		pool.used = pool.used + 1
		local item = pool[pool.used]
		if not item then
			local id = factory.create("#door_" .. key)
			item = { id = id, url = msg.url(nil, id, "panel") }
			pool[pool.used] = item
		end
		local dir = cmd.opens_right and 1 or -1
		local x = lround(cmd.rel_x * REF_W) + (dir == 1 and 4 or 20)
		local y = lround(cmd.rel_y * REF_H) + 24
		if x ~= item.x or y ~= item.y then
			go.set_position(vmath.vector3(x, y, 0), item.id)
			item.x, item.y = x, y
		end
		local flash = key == "d" and u == 0 and (cmd.closed_color_idx + 1) or 0
		if u ~= item.u or dir ~= item.dir or flash ~= item.flash then
			local theta = numeric.clamp(u, 0, 3) * math.pi / 6
			go.set(item.url, "swing", vmath.vector4(math.sin(theta), math.cos(theta), dir, flash))
			item.u, item.dir, item.flash = u, dir, flash
		end
	end
	for _, pool in pairs(self.door_pools) do
		for i = pool.used + 1, #pool do
			local item = pool[i]
			if item.x then
				go.set_position(vmath.vector3(-100, -100, 0), item.id)
				item.x = nil
			end
		end
	end
end

-- Trampolines use one column per target pixel, at the original thickness.
local function eval_parabola(abs_dip)
	local k1, k2 = 1.0 / 3.0, 2.0 / 3.0
	if abs_dip <= 1e-6 then
		return 0.0, 0.0
	elseif abs_dip <= k1 then
		local t = abs_dip / k1
		return -0.05 * t, 1.70 * t
	elseif abs_dip <= k2 then
		local t = (abs_dip - k1) / (k2 - k1)
		return -0.05 + (-0.35 - (-0.05)) * t, 1.70 + (4.25 - 1.70) * t
	end
	local t = (abs_dip - k2) / (1.0 - k2)
	return -0.35 + (0.95 - (-0.35)) * t, 4.25 + (4.80 - 4.25) * t
end

local function parabola(dip)
	local y, depth = eval_parabola(math.abs(dip))
	if dip < 0 then return -y, -depth end
	return y, depth
end

function Renderer:trampolines(cmds, fraction)
	local white = atlas.white
	local abs = math.abs
	for _, cmd in ipairs(cmds) do
		local span_px = lround(cmd.rel_w * REF_W)
		-- Only a stationary, intact strip is guaranteed to be flat for the whole step.
		if span_px > 0 and cmd.dip == 0 and not cmd.previous_dip and not cmd.torn then
			local x, y = lround(cmd.rel_x * REF_W), lround(cmd.rel_y * REF_H)
			local c = cmd.color
			self:quad(x, y, x + span_px, y + 1, white.x, white.y, white.w, white.h,
				false, false, c.r, c.g, c.b, 255)
		elseif span_px > 0 then
			local y0, d = parabola(cmd.previous_dip or cmd.dip)
			local y1, d1
			if cmd.previous_dip then
				self.interpolating = true
				y1, d1 = parabola(cmd.dip)
			end
			local columns = span_px * SCALE
			local half_w = 0.5 * columns
			local center = 0.5 * (columns - 1)
			local left = lround(cmd.rel_x * REF_W)
			local c = cmd.color
			local top = lround(cmd.rel_y * REF_H)
			-- At 4x, merge consecutive columns that match at both ends of the
			-- step. The same runs then work for every interpolation fraction.
			local first, from, to = 0
			for i = 0, columns do
				local a, b
				if i < columns then
					if cmd.torn then
						if i < 2 * SCALE or i >= columns - 2 * SCALE then a = 0 end
					else
						local u = abs((i - center) / half_w)
						local curve = 1.0 - u * u
						a = numeric.round((y0 + d * curve) * SCALE)
						if y1 then b = numeric.round((y1 + d1 * curve) * SCALE) end
					end
				end
				-- A gap or the end of the strip flushes the last visible run.
				if SCALE < 4 or a ~= from or b ~= to then
					if from then
						local dy = to and from + (to - from) * fraction or from
						local py = top + dy / SCALE
						self:quad(left + first / SCALE, py, left + i / SCALE, py + 1,
							white.x, white.y, white.w, white.h, false, false, c.r, c.g, c.b, 255)
					end
					first, from, to = i, a, b
				end
			end
		end
	end
end

-- SDL's software renderer blends a rectangle of alpha a over a pixel as
--   floor(dst * (255 - a) / 255) + floor(src * a / 255)
-- (DRAW_MUL in SDL_blendfillrect.c), while a GPU blend rounds to the nearest level, and the
-- fragment color is cut to 8 bits before blending, so no blend setting can truncate. The
-- rectangles are therefore applied by a shader pass over a copy of the picture
-- (render/overlay_rects.fp), in draw order, given here as constants (16 at most).
local kMaxRects = 16

function Renderer:rects(cmds)
	local n = math.min(#cmds, kMaxRects)
	if #cmds > kMaxRects then
		warn_once(self, "overlay rectangles beyond " .. kMaxRects)
	end
	local rects, colors
	if n > 0 then rects, colors = {}, {} end
	for i = 1, n do
		local cmd = cmds[i]
		local x0 = lround(cmd.rel_x * REF_W)
		local y0 = lround(cmd.rel_y * REF_H)
		local x1 = lround((cmd.rel_x + cmd.rel_w) * REF_W)
		local y1 = lround((cmd.rel_y + cmd.rel_h) * REF_H)
		local c = cmd.color
		rects[i] = vmath.vector4(x0, y0, x0 + math.max(1, x1 - x0), y0 + math.max(1, y1 - y0))
		colors[i] = vmath.vector4(c.r, c.g, c.b, c.a or 255)
	end
	Renderer.shown.rects = n > 0
	if n > 0 then
		go.set(self.rects_url, "rects", rects)
		go.set(self.rects_url, "colors", colors)
	end
	if n ~= self.rect_count then
		self.rect_count = n
		go.set(self.rects_url, "count", vmath.vector4(n, 0, 0, 0))
	end
end

-- Sends all meshes again with the next picture, changed or not (after the program was away, when
-- the phone may have dropped them).
function Renderer:send_again()
	for _, batch in pairs(self.batches) do
		batch.stale = true
	end
end

-- The whole picture, in the layer order of SdlRenderer::render_frame.
function Renderer:frame(draw, fraction)
	self:begin()
	Renderer.shown.neon = nil
	Renderer.shown.player = false
	Renderer.shown.goro, Renderer.shown.goro_first = false, false
	Renderer.shown.meowky, Renderer.shown.meowky_first = false, false
	Renderer.shown.gosenzo, Renderer.shown.gosenzo_first = false, false
	local pool = self.meowkies
	local previous = pool.used
	pool.used = 0
	self.interpolating = false
	self.motion_offset = ((fraction or 1) - 1) * constants.kSimStepSec
	self:images(draw.bg_images or {})
	self:doors(draw.bg_doors or {}, fraction or 1)
	self:trampolines(draw.bg_trampolines or {}, fraction or 1)
	self:texts("bg_text", draw.bg_texts or {})
	self.cur = self.batches.actors
	self:images(draw.hud_images or {})
	self:images(draw.sprites or {})
	self:images(draw.fg_images or {})
	self:texts("fg_text", draw.fg_texts or {})
	self:rects(draw.overlay_rects or {})
	self.cur = self.batches.overlay
	self:images(draw.overlay_images or {})
	self:texts("overlay_text", draw.overlay_texts or {})
	for i = pool.used + 1, previous do
		msg.post(pool[i].url, "disable")
		pool[i].disabled = true
	end
	for _, batch in pairs(self.batches) do
		batch:upload()
	end
end

return Renderer
