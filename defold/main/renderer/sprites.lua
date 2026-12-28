local numeric = require "mappy.support.numeric"
local constants = require "mappy.core.constants"
local lround = numeric.lround
local REF_W, REF_H = constants.kRefW, constants.kRefH
local atlas = require "generated.atlas_map"
local Sprites = {}

-- Keep the original per-panel draw commands for replays. No trap texture is packed.
local colors = constants.colors
local trap_fill = {
	colors.kGreen, colors.kBlue, colors.kYellow, colors.kRed,
	colors.kBlue, colors.kRed, colors.kGreen, colors.kIceWhite,
}
local black = { r = 0, g = 0, b = 0 }

local function solid_rect(batch, x, y, w, h, c)
	batch:quad(x, y, x + w, y + h, atlas.white.x, atlas.white.y, 1, 1,
		false, false, c.r, c.g, c.b, 255)
end

local function trap_panel(batch, cmd)
	local x, y = lround(cmd.rel_x * REF_W), lround(cmd.rel_y * REF_H)
	local frame, w = cmd.frame_index, cmd.frame_w
	if frame == 10 then
		solid_rect(batch, x, y, w, 8, black)
		return
	end
	local rim, fill = colors.kGreen, trap_fill[frame + 1]
	if frame == 8 then rim, fill = colors.kCyan, colors.kOrange end
	solid_rect(batch, x, y, w, 1, rim)
	solid_rect(batch, x, y + 1, w, 3, fill)
	solid_rect(batch, x, y + 4, w, 1, rim)
end

-- The 224x72 artwork is centred on the old sign's anchor offset (84, 27).
-- Keep its glow inside the stage, behind the heading and above CREDIT.
function Sprites.neon(batch, cmd)
	local x, y = lround(cmd.rel_x * REF_W), lround(cmd.rel_y * REF_H)
	local sign = atlas.images["ui/neon"]
	local left, top = x - 28, y - 9
	local first = math.max(34, top)
	local last = math.min(278, top + sign.h)
	if cmd.curtain then
		-- Keep the original silhouette over the cast, even in letter openings.
		-- The descending glow ends at the reveal edge. On return it stops above Mappy.
		if y >= 64 then first = y else last = math.min(last, 90) end
		-- Opaque 176x48 curtain with a 16x16 opening at the bottom right.
		solid_rect(batch, x, y, 176, 32, black)
		solid_rect(batch, x, y + 32, 160, 16, black)
	end
	if first < last then
		batch:quad(left, first, left + sign.w, last, sign.x, sign.y + first - top, sign.w, last - first,
			false, false, 255, 255, 255, 255)
	end
end

-- Sample the same simulation interval as doors, including intermediate refreshes.
-- Keep the draw command untouched so seeking and pausing use the same pose.
local function motion_cell(img, cmd, offset)
	local t = cmd.motion_sec
	if not cmd.motion_held then
		t = t + offset
	end
	local index = math.floor(t * img.frames / img.period + 0.5) % img.frames
	local cols = img.w / cmd.frame_w
	return index % cols * cmd.frame_w, math.floor(index / cols) * img.frame_h
end

function Sprites.draw(batch, cmd, offset, missing)
	if cmd.image == "house/trap_floor" then
		trap_panel(batch, cmd)
		return false
	end

	-- Replays address the original strips. Only the renderer translates
	-- the score frames to the separate SVG sheets in the atlas.
	local image, frame = cmd.image, cmd.frame_index or 0
	if image == "sprites/goro" and (frame == 11 or frame == 12) then
		image, frame = "sprites/goro_signs", frame - 11
	elseif image == "sprites/bell" and frame == 2 then
		image, frame = "sprites/score_1000", 0
	end
	local img = atlas.images[image]
	if not img then
		local key = tostring(image)
		if not missing[key] then
			missing[key] = true
			print("drawlist_renderer: nothing to draw for image " .. key)
		end
		return false
	end
	local moving = false
	local frame_w = cmd.frame_w or 0
	local src_y = cmd.src_y or 0
	local src_w = (frame_w > 0) and frame_w or img.w
	local src_h = ((cmd.src_h or 0) > 0) and cmd.src_h or (img.h - src_y)
	local src_x = (frame_w > 0) and frame * frame_w or 0
	if img.frames then
		src_x, src_y = motion_cell(img, cmd, offset)
		moving = not cmd.motion_held
		src_h = img.frame_h
	end
	local rel_w = ((cmd.rel_w or 0) > 0) and cmd.rel_w or (src_w / REF_W)
	local rel_h = ((cmd.rel_h or 0) > 0) and cmd.rel_h or (src_h / REF_H)
	local x0 = lround(cmd.rel_x * REF_W)
	local y0 = lround(cmd.rel_y * REF_H)
	local x1 = lround((cmd.rel_x + rel_w) * REF_W)
	local y1 = lround((cmd.rel_y + rel_h) * REF_H)
	batch:quad(x0, y0, x1, y1, img.x + src_x, img.y + src_y, src_w, src_h,
		cmd.flip_h, cmd.flip_v, 255, 255, 255, 255)
	return moving
end

return Sprites
