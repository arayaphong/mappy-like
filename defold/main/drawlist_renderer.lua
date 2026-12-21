-- Turns a FrameDrawList (the game's draw commands, coordinates relative to the 224x288 picture)
-- into quads on the draw-list mesh, one texture (defold/generated/atlas.png) for everything.
-- The geometry follows SdlRenderer (reimpl/src/platform/sdl_renderer.cpp) so the pictures match
-- pixel for pixel: every edge is lround(rel * 224) or lround(rel * 288), as SDL computes it.
-- Layer order is the order of render_frame(); doors and trampolines come in phase 5.

local numeric = require "mappy.support.numeric"
local atlas = require "generated.atlas_map"

local lround = numeric.lround
local REF_W, REF_H = 224, 288
local AW, AH = atlas.width, atlas.height

local Renderer = {}
Renderer.__index = Renderer

-- mesh_url: the mesh component that draws with render/drawlist.material.
function Renderer.new(mesh_url)
	local self = setmetatable({}, Renderer)
	self.mesh_url = mesh_url
	self.capacity = 0
	self.count = 0
	self.pos, self.uv, self.col = {}, {}, {}
	self.missing = {}
	return self
end

function Renderer:begin()
	self.count = 0
end

-- One quad: picture pixels x0..x1, y0..y1; atlas pixels sx, sy, sw, sh; color 0..255 components.
function Renderer:quad(x0, y0, x1, y1, sx, sy, sw, sh, flip_h, flip_v, r, g, b, a)
	local u0, u1 = sx / AW, (sx + sw) / AW
	-- Defold stores textures bottom row first, so v counts up from the bottom of the atlas.
	local v0, v1 = 1 - sy / AH, 1 - (sy + sh) / AH
	if flip_h then u0, u1 = u1, u0 end
	if flip_v then v0, v1 = v1, v0 end
	r, g, b, a = r / 255, g / 255, b / 255, a / 255
	local pos, uv, col = self.pos, self.uv, self.col
	local corners = {
		{ x0, y0, u0, v0 }, { x1, y0, u1, v0 }, { x1, y1, u1, v1 },
		{ x0, y0, u0, v0 }, { x1, y1, u1, v1 }, { x0, y1, u0, v1 },
	}
	for _, c in ipairs(corners) do
		local n = self.count
		pos[n * 3 + 1], pos[n * 3 + 2], pos[n * 3 + 3] = c[1], c[2], 0
		uv[n * 2 + 1], uv[n * 2 + 2] = c[3], c[4]
		col[n * 4 + 1], col[n * 4 + 2], col[n * 4 + 3], col[n * 4 + 4] = r, g, b, a
		self.count = n + 1
	end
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
local function code_points(s)
	local out, i, n = {}, 1, #s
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
		out[#out + 1] = cp
		i = i + len
	end
	return out
end

-- Text: the font is an 8x8 grid, so a string is a row of 8x8 cells from its left edge
-- (the size of the SDL_ttf surface is 8 per character by 8).
function Renderer:texts(cmds)
	local gs = atlas.glyph_size
	for _, cmd in ipairs(cmds) do
		local cps = code_points(cmd.text)
		if #cps > 0 then
			local x0 = lround(cmd.rel_x * REF_W)
			local y0 = lround(cmd.rel_y * REF_H)
			local x1 = lround((cmd.rel_x + (#cps * gs) / REF_W) * REF_W)
			local y1 = lround((cmd.rel_y + gs / REF_H) * REF_H)
			local c = cmd.color
			local step = (x1 - x0) / #cps
			for i, cp in ipairs(cps) do
				local glyph = atlas.glyphs[cp]
				if not glyph then
					warn_once(self, string.format("glyph U+%04X", cp))
				elseif cp ~= 0x20 then
					local gx0 = x0 + (i - 1) * step
					self:quad(gx0, y0, gx0 + step, y1, glyph.x, glyph.y, gs, gs, false, false, c.r, c.g, c.b, 255)
				end
			end
		end
	end
end

function Renderer:rects(cmds)
	local white = atlas.white
	for _, cmd in ipairs(cmds) do
		local x0 = lround(cmd.rel_x * REF_W)
		local y0 = lround(cmd.rel_y * REF_H)
		local x1 = lround((cmd.rel_x + cmd.rel_w) * REF_W)
		local y1 = lround((cmd.rel_y + cmd.rel_h) * REF_H)
		x1 = math.max(x0 + 1, x1)
		y1 = math.max(y0 + 1, y1)
		local c = cmd.color
		self:quad(x0, y0, x1, y1, white.x, white.y, white.w, white.h, false, false, c.r, c.g, c.b, c.a or 255)
	end
end

local function not_yet(self, cmds, what)
	if cmds and #cmds > 0 then
		warn_once(self, what .. " (phase 5)")
	end
end

-- The whole picture, in the layer order of SdlRenderer::render_frame.
function Renderer:frame(draw)
	self:begin()
	self:images(draw.bg_images or {})
	not_yet(self, draw.bg_doors, "doors")
	not_yet(self, draw.bg_trampolines, "trampolines")
	self:texts(draw.bg_texts or {})
	self:images(draw.hud_images or {})
	self:images(draw.sprites or {})
	self:images(draw.fg_images or {})
	self:texts(draw.fg_texts or {})
	self:rects(draw.overlay_rects or {})
	self:images(draw.overlay_images or {})
	self:texts(draw.overlay_texts or {})
	self:upload()
end

-- Puts the quads on the mesh. The buffer grows in powers of two; the unused tail is left as
-- zero-area triangles.
function Renderer:upload()
	local needed = math.max(6, self.count)
	if needed > self.capacity then
		local cap = math.max(64, self.capacity)
		while cap < needed do cap = cap * 2 end
		self.capacity = cap
		self.buffer = buffer.create(cap, {
			{ name = hash("position"), type = buffer.VALUE_TYPE_FLOAT32, count = 3 },
			{ name = hash("texcoord0"), type = buffer.VALUE_TYPE_FLOAT32, count = 2 },
			{ name = hash("color0"), type = buffer.VALUE_TYPE_FLOAT32, count = 4 },
		})
		self.prev_count = cap
	end
	local sp = buffer.get_stream(self.buffer, "position")
	local st = buffer.get_stream(self.buffer, "texcoord0")
	local sc = buffer.get_stream(self.buffer, "color0")
	local pos, uv, col = self.pos, self.uv, self.col
	local n = self.count
	for i = 1, n * 3 do sp[i] = pos[i] end
	for i = 1, n * 2 do st[i] = uv[i] end
	for i = 1, n * 4 do sc[i] = col[i] end
	-- Clear what the last frame left beyond this one.
	for i = n * 3 + 1, (self.prev_count or 0) * 3 do sp[i] = 0 end
	self.prev_count = n
	local res = go.get(self.mesh_url, "vertices")
	resource.set_buffer(res, self.buffer)
end

return Renderer
