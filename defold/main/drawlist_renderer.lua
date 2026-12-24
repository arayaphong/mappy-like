-- Turns a FrameDrawList (the game's draw commands, coordinates relative to the 224x288 picture)
-- into quads on the draw-list meshes, one texture (defold/generated/atlas.png) for everything.
-- Drawn in this order by render/mappy.render_script:
--   main     mesh: every layer up to fg_texts (alpha blending)
--   rects    the overlay rectangles, as constants of a full-picture shader pass (Renderer:rects)
--   overlay  mesh: overlay images and overlay texts (alpha blending)
-- The geometry follows SdlRenderer (reimpl/src/platform/sdl_renderer.cpp) so the pictures match
-- pixel for pixel: every edge is lround(rel * 224) or lround(rel * 288), as SDL computes it.
-- Layer order is the order of render_frame().

local numeric = require "mappy.support.numeric"
local atlas = require "generated.atlas_map"

local lround = numeric.lround
local REF_W, REF_H = 224, 288
local AW, AH = atlas.width, atlas.height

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

-- urls: the mesh components main and overlay, and rects, the full-picture pass of the overlay
-- rectangles (render/overlay_rects.material).
function Renderer.new(urls)
	local self = setmetatable({}, Renderer)
	self.batches = { main = Batch.new(urls.main), overlay = Batch.new(urls.overlay) }
	self.rects_url = urls.rects
	self.rect_count = -1
	self.cur = self.batches.main
	self.missing = {}
	self.code_points = {}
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

function Renderer:images(cmds)
	for _, cmd in ipairs(cmds) do
		local img = atlas.images[cmd.image]
		if not img then
			warn_once(self, "image " .. tostring(cmd.image))
		else
			local frame_w = cmd.frame_w or 0
			local src_y = cmd.src_y or 0
			local src_w = (frame_w > 0) and frame_w or img.w
			local src_h = ((cmd.src_h or 0) > 0) and cmd.src_h or (img.h - src_y)
			local src_x = (frame_w > 0) and ((cmd.frame_index or 0) * frame_w) or 0
			local rel_w = ((cmd.rel_w or 0) > 0) and cmd.rel_w or (src_w / REF_W)
			local rel_h = ((cmd.rel_h or 0) > 0) and cmd.rel_h or (src_h / REF_H)
			local x0 = lround(cmd.rel_x * REF_W)
			local y0 = lround(cmd.rel_y * REF_H)
			local x1 = lround((cmd.rel_x + rel_w) * REF_W)
			local y1 = lround((cmd.rel_y + rel_h) * REF_H)
			self:quad(x0, y0, x1, y1, img.x + src_x, img.y + src_y, src_w, src_h,
				cmd.flip_h, cmd.flip_v, 255, 255, 255, 255)
		end
	end
end

-- UTF-8 code points of a string (Lua 5.1 has no utf8 library).
local function code_points(s, out)
	local count, i, n = 0, 1, #s
	while i <= n do
		local c = s:byte(i)
		local cp, len
		if c < 0x80 then cp, len = c, 1
		elseif c < 0xE0 then cp, len = c % 0x20, 2
		elseif c < 0xF0 then cp, len = c % 0x10, 3
		else cp, len = c % 0x08, 4 end
		for k = 1, len - 1 do
			cp = cp * 64 + (s:byte(i + k) or 0x80) % 0x40
		end
		count = count + 1
		out[count] = cp
		i = i + len
	end
	return count
end

-- Text: the font is an 8x8 grid, so a string is a row of 8x8 cells from its left edge
-- Negative U marks a glyph for the native-resolution text pass.
function Renderer:texts(cmds)
	local gs = atlas.glyph_size
	for _, cmd in ipairs(cmds) do
		local cps = self.code_points
		local count = code_points(cmd.text, cps)
		if count > 0 then
			local x0 = lround(cmd.rel_x * REF_W)
			local y0 = lround(cmd.rel_y * REF_H)
			local x1 = lround((cmd.rel_x + (count * gs) / REF_W) * REF_W)
			local y1 = lround((cmd.rel_y + gs / REF_H) * REF_H)
			local c = cmd.color
			local step = (x1 - x0) / count
			for i = 1, count do
				local cp = cps[i]
				local glyph = atlas.glyphs[cp]
				if not glyph then
					warn_once(self, string.format("glyph U+%04X", cp))
				elseif cp ~= 0x20 then
					local gx0 = x0 + (i - 1) * step
					self:quad(gx0, y0, gx0 + step, y1, glyph.x - AW, glyph.y, gs, gs, false, false, c.r, c.g, c.b, 255)
				end
			end
		end
	end
end

local function img_quad(self, img, sx, sy, sw, sh, x0, y0, x1, y1)
	self:quad(x0, y0, x1, y1, img.x + sx, img.y + sy, sw, sh, false, false, 255, 255, 255, 255)
end

-- Door panels: keyframes 0-3 drawn whole, in-between progress as a stretched slice of the next
-- keyframe (SdlRenderer::draw_doors).
local kNormalBoxes = { [0] = { 3.0, 2.0 }, { 4.0, 9.0 }, { 4.0, 14.0 }, { 5.0, 16.0 } }
local kPowerBoxes = { [0] = { 18.0, 4.0 }, { 8.0, 13.0 }, { 3.0, 17.0 }, { 0.0, 18.0 } }
local kSnap = 1e-4

function Renderer:doors(cmds, fraction)
	local floor, abs, min, max = math.floor, math.abs, math.min, math.max
	for _, cmd in ipairs(cmds) do
		local u = cmd.swing
		if cmd.previous_swing then
			self.interpolating = true
			u = cmd.previous_swing + (u - cmd.previous_swing) * fraction
		end
		u = numeric.clamp(u, 0.0, 3.0)
		local y0 = lround(cmd.rel_y * REF_H)
		local y1 = lround((cmd.rel_y + 24.0 / REF_H) * REF_H)
		local whole_x0 = lround(cmd.rel_x * REF_W)
		local whole_x1 = lround((cmd.rel_x + 24.0 / REF_W) * REF_W)
		if not (cmd.is_power or (cmd.power_leaf and u > 2)) then
			local img = atlas.images["house/door_normal"]
			if not img then
				warn_once(self, "image house/door_normal")
			else
				local src_y = cmd.opens_right and 0 or 24
				local snapped = false
				for kf = 0, 3 do
					if abs(u - kf) < kSnap then
						img_quad(self, img, kf * 24, src_y, 24, 24, whole_x0, y0, whole_x1, y1)
						snapped = true
						break
					end
				end
				if not snapped then
					local seg = min(2, floor(u))
					local t = u - seg
					local a, b = kNormalBoxes[seg], kNormalBoxes[seg + 1]
					local ax = cmd.opens_right and a[1] or (24.0 - (a[1] + a[2]))
					local bx = cmd.opens_right and b[1] or (24.0 - (b[1] + b[2]))
					local cur_x = ax + (bx - ax) * t
					local cur_w = a[2] + (b[2] - a[2]) * t
					local x0 = lround((cmd.rel_x + cur_x / REF_W) * REF_W)
					local x1 = lround((cmd.rel_x + (cur_x + cur_w) / REF_W) * REF_W)
					self:stretched(img, (seg + 1) * 24 + numeric.trunc(bx), src_y, numeric.trunc(b[2]), 24,
						x0, y0, max(x0 + 1, x1), y1)
				end
			end
		else
			local src_y = cmd.opens_right and 24 or 0
			if u < kSnap then
				local img = atlas.images["house/door_power"]
				if not img then
					warn_once(self, "image house/door_power")
				else
					local post_dx = cmd.opens_right and 0.0 or 16.0
					local x0 = lround((cmd.rel_x + post_dx / REF_W) * REF_W)
					local x1 = lround((cmd.rel_x + (post_dx + 8.0) / REF_W) * REF_W)
					img_quad(self, img, cmd.closed_color_idx * 8, src_y, 8, 24, x0, y0, x1, y1)
				end
			else
				local img = atlas.images["house/door_power_open"]
				if not img then
					warn_once(self, "image house/door_power_open")
				else
					local open_src_y = (cmd.swing_color_idx * 2 + (cmd.opens_right and 1 or 0)) * 24
					local snapped = false
					for kf = 1, 3 do
						if abs(u - kf) < kSnap then
							img_quad(self, img, (kf - 1) * 24, open_src_y, 24, 24, whole_x0, y0, whole_x1, y1)
							snapped = true
							break
						end
					end
					if not snapped then
						local seg = min(2, floor(u))
						local t = u - seg
						local a, b = kPowerBoxes[seg], kPowerBoxes[seg + 1]
						local ax = cmd.opens_right and (24.0 - (a[1] + a[2])) or a[1]
						local bx = cmd.opens_right and (24.0 - (b[1] + b[2])) or b[1]
						local cur_x = ax + (bx - ax) * t
						local cur_w = a[2] + (b[2] - a[2]) * t
						local x0 = lround((cmd.rel_x + cur_x / REF_W) * REF_W)
						local x1 = lround((cmd.rel_x + (cur_x + cur_w) / REF_W) * REF_W)
						self:stretched(img, seg * 24 + numeric.trunc(bx), open_src_y, numeric.trunc(b[2]), 24,
							x0, y0, max(x0 + 1, x1), y1)
					end
				end
			end
		end
	end
end

-- A source slice drawn into a box of another width. Each destination column samples one source
-- column, chosen the way SDL's software scaler does (see stretch_column).
function Renderer:stretched(img, sx, sy, sw, sh, x0, y0, x1, y1)
	local dw = x1 - x0
	if dw == sw then
		return img_quad(self, img, sx, sy, sw, sh, x0, y0, x1, y1)
	end
	for i = 0, dw - 1 do
		local col = self.stretch_column(i, sw, dw)
		img_quad(self, img, sx + col, sy, 1, sh, x0 + i, y0, x0 + i + 1, y1)
	end
end

-- Nearest-neighbour column for destination column i of dw, from a source of sw columns
-- (sampled at the column's centre, as a GPU does).
function Renderer.stretch_column(i, sw, dw)
	return math.floor((i + 0.5) * sw / dw)
end

-- Trampolines: a 1 px column per x on a parabola (SdlRenderer::draw_trampolines).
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
	local abs, max = math.abs, math.max
	for _, cmd in ipairs(cmds) do
		local span_px = lround(cmd.rel_w * REF_W)
		-- A flat strip has uniform colour. Keep every column while interpolating,
		-- including the step that ends at zero dip.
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
			local half_w = 0.5 * span_px
			local center = 0.5 * (span_px - 1)
			local c = cmd.color
			for i = 0, span_px - 1 do
				local u = abs((i - center) / half_w)
				local curve = 1.0 - u * u
				local dy_px = numeric.round(y0 + d * curve)
				if y1 then
					-- Match the original pixel positions exactly at both ends of the step.
					dy_px = dy_px + (numeric.round(y1 + d1 * curve) - dy_px) * fraction
				end
				local skip = false
				if cmd.torn then
					if i >= 2 and i < span_px - 2 then
						skip = true
					end
					dy_px = 0.0
				end
				if not skip then
					local x0 = lround((cmd.rel_x + i / REF_W) * REF_W)
					local x1 = lround((cmd.rel_x + (i + 1) / REF_W) * REF_W)
					-- Keep fractional motion in the geometry and use the full colour on one row.
					local py = lround(cmd.rel_y * REF_H) + dy_px
					self:quad(x0, py, max(x0 + 1, x1), py + 1, white.x, white.y, white.w, white.h,
						false, false, c.r, c.g, c.b, 255)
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

-- Sends both meshes again with the next picture, changed or not (after the program was away, when
-- the phone may have dropped them).
function Renderer:send_again()
	for _, batch in pairs(self.batches) do
		batch.stale = true
	end
end

-- The whole picture, in the layer order of SdlRenderer::render_frame.
function Renderer:frame(draw, fraction)
	self:begin()
	self:images(draw.bg_images or {})
	self.interpolating = false
	self:doors(draw.bg_doors or {}, fraction or 1)
	self:trampolines(draw.bg_trampolines or {}, fraction or 1)
	Renderer.shown.background_text = draw.bg_texts and #draw.bg_texts > 0
	self:texts(draw.bg_texts or {})
	self:images(draw.hud_images or {})
	self:images(draw.sprites or {})
	self:images(draw.fg_images or {})
	self:texts(draw.fg_texts or {})
	self:rects(draw.overlay_rects or {})
	self.cur = self.batches.overlay
	self:images(draw.overlay_images or {})
	self:texts(draw.overlay_texts or {})
	for _, batch in pairs(self.batches) do
		batch:upload()
	end
end

return Renderer
