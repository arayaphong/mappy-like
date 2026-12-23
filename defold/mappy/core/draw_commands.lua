-- Port of reimpl/src/core/draw_commands.hpp: the engine-agnostic draw list one step produces.
-- Every command is a fresh table (C++ copies these structs by value), made by the functions here
-- with the same defaults as the C++ member initializers.

local M = {}

-- RgbColor (default white).
function M.rgb(r, g, b)
	return { r = r or 255, g = g or 255, b = b or 255 }
end

function M.rgb_equal(a, c)
	return a.r == c.r and a.g == c.g and a.b == c.b
end

-- RgbaColor (default opaque black).
function M.rgba(r, g, b, a)
	return { r = r or 0, g = g or 0, b = b or 0, a = a or 255 }
end

-- ImageDrawCmd: a whole image of assets/<image>.png, or one strip piece of it when frame_w > 0.
-- Coordinates are fractions of the 224x288 picture; rel_w / rel_h <= 0 means the image's own size.
function M.image_cmd()
	return {
		image = "",
		frame_index = 0,
		frame_w = 0,
		src_h = 0,
		src_y = 0,
		rel_x = 0.0,
		rel_y = 0.0,
		rel_w = 0.0,
		rel_h = 0.0,
		flip_h = false,
		flip_v = false,
	}
end

-- RectDrawCmd.
function M.rect_cmd()
	return { rel_x = 0.0, rel_y = 0.0, rel_w = 0.0, rel_h = 0.0, color = M.rgba() }
end

-- TextDrawCmd: UTF-8 text in the game font, left/top edge as fractions of the picture.
function M.text_cmd(text, rel_x, rel_y, color)
	return { text = text or "", rel_x = rel_x or 0.0, rel_y = rel_y or 0.0, color = color or M.rgb() }
end

-- TrampolineDrawCmd: dip in [-1, +1] (0 flat, +1 deepest, -2/3 rebound).
function M.trampoline_cmd()
	return { rel_x = 0.0, rel_y = 0.0, rel_w = 0.0, dip = 0.0, torn = false, color = M.rgb() }
end

-- DoorDrawCmd: progress 0 closed .. 3 open.
function M.door_cmd()
	return {
		rel_x = 0.0,
		rel_y = 0.0,
		progress = 0.0,
		is_power = false,
		opens_right = true,
		closed_color_idx = 0,
		leaf_color_idx = 0,
		swing = 0.0, -- progress as drawn, also between the pictures
		swing_color_idx = 0,
	}
end

-- FrameDrawList layer names, in drawing order (SdlRenderer::render_frame).
M.LAYERS = {
	"bg_images", "bg_doors", "bg_trampolines", "bg_texts", "hud_images", "sprites",
	"fg_images", "fg_texts", "overlay_rects", "overlay_images", "overlay_texts",
}

function M.frame_draw_list()
	local out = {}
	for _, name in ipairs(M.LAYERS) do
		out[name] = {}
	end
	return out
end

-- FrameDrawList::clear (keeps the same table, like the C++ object).
function M.clear(list)
	for _, name in ipairs(M.LAYERS) do
		list[name] = {}
	end
end

return M
