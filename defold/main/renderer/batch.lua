-- One atlas mesh. Reuse its vertex arrays, Defold streams and upload state.
local atlas = require "generated.atlas_map"
local AW, AH = atlas.width, atlas.height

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
		self:submit()
	end
end

function Batch:submit()
	self.stale = false
	resource.set_buffer(self.resource, self.buffer)
end

function Batch.upload_all(batches)
	for _, batch in pairs(batches) do
		batch:upload()
	end
end

-- One quad: picture pixels x0..x1, y0..y1; atlas pixels sx, sy, sw, sh; color 0..255 components.
function Batch:quad(x0, y0, x1, y1, sx, sy, sw, sh, flip_h, flip_v, r, g, b, a)
	local u0, u1 = sx / AW, (sx + sw) / AW
	-- Defold stores textures bottom row first, so v counts up from the bottom of the atlas.
	local v0, v1 = 1 - sy / AH, 1 - (sy + sh) / AH
	if flip_h then u0, u1 = u1, u0 end
	if flip_v then v0, v1 = v1, v0 end
	r, g, b, a = r / 255, g / 255, b / 255, a / 255
	self:raw_quad(x0, y0, x1, y1, u0, v0, u1, v1, r, g, b, a)
end

-- A quad with texture coordinates and color (0..1) already worked out.
function Batch:raw_quad(x0, y0, x1, y1, u0, v0, u1, v1, r, g, b, a)
	local pos, uv, col = self.pos, self.uv, self.col
	-- Two triangles, written out: this runs for every quad of every picture, so it makes no tables.
	local n = self.count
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
	self.count = n + 6
end

-- A square picture turned about its middle and drawn rx by ry, half sizes.
function Batch:turned_quad(x, y, rx, ry, turn, sx, sy, sw, sh, alpha)
	local n = self.count
	self:quad(0, 0, 0, 0, sx, sy, sw, sh, false, false, 255, 255, 255, 255 * (alpha or 1))
	local c, s = math.cos(turn), math.sin(turn)
	local pos, p = self.pos, n * 3
	-- The corners in the order of raw_quad: two triangles from the top left one.
	local ax, ay = (-c + s) * rx, (-s - c) * ry
	local bx, by = (c + s) * rx, (s - c) * ry
	pos[p + 1], pos[p + 2] = x + ax, y + ay
	pos[p + 4], pos[p + 5] = x + bx, y + by
	pos[p + 7], pos[p + 8] = x - ax, y - ay
	pos[p + 10], pos[p + 11] = x + ax, y + ay
	pos[p + 13], pos[p + 14] = x - ax, y - ay
	pos[p + 16], pos[p + 17] = x - bx, y - by
end

return Batch
