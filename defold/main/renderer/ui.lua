local numeric = require "mappy.support.numeric"
local constants = require "mappy.core.constants"
local lround = numeric.lround
local REF_W, REF_H = constants.kRefW, constants.kRefH
local atlas = require "generated.atlas_map"
local UI = {}

-- Keep Defold labels for reuse. The draw list specifies 8-pixel cells even
-- for symbols whose advance in the typeface differs from the digits. scale: larger letters.
local function put_label(pool, layer, ch, x, y, c, scale)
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
	if (item.scale or 1) ~= scale then
		go.set_scale(scale, item.id)
		item.scale, item.x = scale, nil
	end
	if item.x ~= x or item.y ~= y then
		go.set_position(vmath.vector3(x + 4 * scale, REF_H - y - 4 * scale, 0), item.id)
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

function UI.texts(labels, layer, batch, cmds)
	local pool = labels[layer]
	local previous = pool.used or 0
	pool.used = 0
	for _, cmd in ipairs(cmds) do
		local x, y = lround(cmd.rel_x * REF_W), lround(cmd.rel_y * REF_H)
		for _, ch in next_glyph, cmd.text, 0 do
			if ch == "─" then
				-- Keep adjacent header rules continuous across label cells.
				local c, w = cmd.color, atlas.white
				batch:quad(x, y+3, x+8, y+4, w.x, w.y, 1, 1, false, false, c.r, c.g, c.b, 255)
			elseif ch ~= " " then
				put_label(pool, layer, ch, x, y, cmd.color, cmd.scale or 1)
			end
			x = x + 8 * (cmd.scale or 1)
		end
	end
	for i = pool.used + 1, previous do
		go.set(pool[i].url, "text", "")
		pool[i].ch = nil
	end
end

-- The overlay shader blends each rectangle over a copy of the picture, in
-- command order. Its uniform arrays have room for this many rectangles.
local kMaxRects = 16

function UI.rects(overlay, cmds)
	local n = math.min(#cmds, kMaxRects)
	if #cmds > kMaxRects and not overlay.warned then
		overlay.warned = true
		print("drawlist_renderer: nothing to draw for overlay rectangles beyond " .. kMaxRects)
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
	if n > 0 then
		go.set(overlay.url, "rects", rects)
		go.set(overlay.url, "colors", colors)
	end
	if n ~= overlay.count then
		overlay.count = n
		go.set(overlay.url, "count", vmath.vector4(n, 0, 0, 0))
	end
	return n > 0
end

return UI
