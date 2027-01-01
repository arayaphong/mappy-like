-- the engine-agnostic draw list one step produces.
-- Snapshot lists own fresh commands. The window can reuse storage until the next clear.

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
-- Keep private storage out of serialized commands. Each window list owns its pool.
local pools = setmetatable({}, { __mode = "k" })

local function borrow(list)
	local pool = pools[list]
	local cmd
	if pool then
		pool.used = pool.used + 1
		cmd = pool[pool.used]
		if not cmd then
			cmd = {}
			pool[pool.used] = cmd
		end
	else
		cmd = {}
	end
	return cmd
end

function M.image_cmd(list)
	local cmd = borrow(list)
	cmd.image = ""
	cmd.frame_index, cmd.frame_w, cmd.src_h, cmd.src_y = 0, 0, 0, 0
	cmd.rel_x, cmd.rel_y, cmd.rel_w, cmd.rel_h = 0, 0, 0, 0
	cmd.flip_h, cmd.flip_v = false, false
	-- Only the renderer samples animation time. Replays keep their original poses.
	cmd.motion_sec, cmd.motion_held, cmd.motion_rate, cmd.mappy_act = nil, nil, nil, nil
	cmd.goro_act, cmd.goro_right, cmd.goro_sign = nil, nil, nil
	cmd.roof_hidden, cmd.roof_offset_x = nil, nil
	cmd.meowky_act, cmd.meowky_right, cmd.meowky_floor_offset = nil, nil, nil
	cmd.walk_x, cmd.walk_prev_x, cmd.walk_prev_sec = nil, nil, nil
	cmd.gosenzo_act, cmd.gosenzo_right = nil, nil
	cmd.daze_sec, cmd.daze_still = nil, nil
	cmd.charm_sec, cmd.charm_left_sec, cmd.charm_held, cmd.thinking = nil, nil, nil, nil
	cmd.run_px, cmd.run_left_sec, cmd.run_pose_sec = nil, nil, nil
	return cmd
end

-- RectDrawCmd.
function M.rect_cmd()
	return { rel_x = 0.0, rel_y = 0.0, rel_w = 0.0, rel_h = 0.0, color = M.rgba() }
end

-- TextDrawCmd: UTF-8 text in the game font, left/top edge as fractions of the picture.
function M.text_cmd(text, rel_x, rel_y, color, layer)
	local cmd = borrow(layer)
	cmd.text, cmd.rel_x, cmd.rel_y, cmd.color = text or "", rel_x or 0.0, rel_y or 0.0, color or M.rgb()
	cmd.scale = nil -- 2 doubles the letters.
	return cmd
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

-- Only use this for a scratch picture. Clearing invalidates all its borrowed commands.
function M.reusable_draw_list()
	local list = M.frame_draw_list()
	pools[list] = { used = 0 }
	pools[list.fg_texts] = { used = 0 }
	return list
end

function M.clear(list)
	local pool = pools[list]
	if pool then
		pool.used = 0
		pools[list.fg_texts].used = 0
	end
	for _, name in ipairs(M.LAYERS) do
		if pool then
			local layer = list[name]
			for i = #layer, 1, -1 do layer[i] = nil end
		else
			list[name] = {}
		end
	end
end

return M
