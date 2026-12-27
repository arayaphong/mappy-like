-- Fixed parts of a mansion, sampled through the current camera.
local constants = require "mappy.core.constants"
local dc = require "mappy.core.draw_commands"
local Camera = require "mappy.world.camera"
local trunc = require("mappy.support.numeric").trunc

local kRefW, kRefH = constants.kRefW, constants.kRefH
local abs, max = math.abs, math.max
local kPiece = 8
local kDoorwayTop = 168
local kFoundationY, kFoundationH = 192, 16

local MansionStructure = {}
MansionStructure.__index = MansionStructure

-- A joint overlay supplies the top of the wall in some layouts.
local function wall_top(layout, wx)
	for _, o in ipairs(layout.overlays) do
		if not o.trampoline_post and o.frame >= 4 and o.frame <= 6
			and abs(o.wx - wx) < 0.5 and abs(o.uy - layout.walls_uy) < 0.5 then
			return kPiece
		end
	end
	return 0
end

local function body_edges(span)
	local left = span.x_left + (span.has_left_cap and kPiece or 0)
	local right = span.x_right - (span.has_right_cap and kPiece or 0)
	return left, right
end

-- Cut out the fixed hatches once, in world coordinates. Adjacent or
-- overlapping openings can arrive in any order.
local function beam_body(beam, overlays)
	local left, right = body_edges(beam)
	local hatches, spans = {}, {}
	for _, o in ipairs(overlays) do
		if o.frame == 7 and not o.trampoline_post and abs(o.uy - beam.uy) < 0.5
			and o.wx + kPiece > left and o.wx < right then
			hatches[#hatches + 1] = o.wx
		end
	end
	table.sort(hatches)
	for _, x in ipairs(hatches) do
		if x > left then
			spans[#spans + 1] = { x = left, width = x - left }
		end
		left = max(left, x + kPiece)
	end
	if right > left then
		spans[#spans + 1] = { x = left, width = right - left }
	end
	return spans
end

function MansionStructure.new(layout)
	local bodies = {}
	for i, beam in ipairs(layout.beams) do
		bodies[i] = beam_body(beam, layout.overlays)
	end
	return setmetatable({
		layout = layout,
		beam_bodies = bodies,
		left_top = wall_top(layout, layout.left_wall_wx),
		right_top = wall_top(layout, layout.right_wall_wx),
	}, MansionStructure)
end

local function piece(out, cam, image, frame, wx, uy, width, frame_w)
	local sx = cam:world_to_screen_x(wx)
	width = width or kPiece
	if sx + width <= 0 or sx >= kRefW then return end
	local cmd = dc.image_cmd(out)
	cmd.image = image
	cmd.frame_index = frame
	cmd.frame_w = frame_w or kPiece
	cmd.rel_x = sx / kRefW
	cmd.rel_y = Camera.to_rel_y(uy)
	cmd.rel_w = width / kRefW
	out.bg_images[#out.bg_images + 1] = cmd
	return cmd
end

local function wall(out, cam, layout, frame, wx, top, open)
	local cmd = piece(out, cam, layout.walls_image, frame, wx, layout.walls_uy + top)
	if not cmd then return end
	if open or top > 0 then
		local bottom = open and kDoorwayTop or kFoundationY + kFoundationH
		cmd.src_y, cmd.src_h = top, bottom - top
		cmd.rel_h = cmd.src_h / kRefH
	end
	if open then
		-- Leave the brick base in place below the entrance.
		local base = piece(out, cam, layout.walls_image, frame, wx, layout.walls_uy + kFoundationY)
		base.src_y, base.src_h = kFoundationY, kFoundationH
		base.rel_h = kFoundationH / kRefH
	end
end

local function beams(out, cam, layout, bodies)
	local image = layout.beam_image
	if image == "" then return end
	for i, beam in ipairs(layout.beams) do
		for _, span in ipairs(bodies[i]) do
			piece(out, cam, image, 1, span.x, beam.uy, span.width)
		end
		if beam.has_left_cap then
			piece(out, cam, image, 0, beam.x_left, beam.uy)
		end
		if beam.has_right_cap then
			piece(out, cam, image, 3, beam.x_right - kPiece, beam.uy)
		end
		-- A spent power door gets an ordinary notch on respawn.
		for _, x in ipairs(beam.notches) do
			piece(out, cam, image, 2, x, beam.uy)
		end
		for _, x in ipairs(beam.power_notches) do
			piece(out, cam, image, 4, x, beam.uy)
		end
	end
end

local function foundations(out, cam, layout)
	local caps = layout.foundation_caps_image
	if caps == "" or layout.foundation_image == "" then return end
	for _, f in ipairs(layout.foundations) do
		local left, right = body_edges(f)
		if f.has_left_cap then
			piece(out, cam, caps, 0, f.x_left, f.uy)
		end
		if right > left then
			piece(out, cam, layout.foundation_image, 0, left, f.uy, right - left, trunc(right - left))
		end
		if f.has_right_cap then
			piece(out, cam, caps, 1, f.x_right - kPiece, f.uy)
		end
	end
end

local function roof(out, image, scroll, uy)
	if image == "" then return end
	local cmd = dc.image_cmd(out)
	cmd.image = image
	cmd.rel_x = -scroll
	cmd.rel_y = Camera.to_rel_y(uy)
	out.fg_images[#out.fg_images + 1] = cmd
end

function MansionStructure:emit_draw(out, cam, entry_open)
	local layout = self.layout
	if layout.walls_image ~= "" then
		wall(out, cam, layout, 0, layout.left_wall_wx, self.left_top, false)
		wall(out, cam, layout, 1, layout.right_wall_wx, self.right_top, entry_open)
	end
	beams(out, cam, layout, self.beam_bodies)
	foundations(out, cam, layout)
	for _, o in ipairs(layout.overlays) do
		piece(out, cam, layout.decor_image, o.frame, o.wx, o.uy)
	end
	-- Both roof strips cover sprites at the chimney.
	local scroll = cam:scroll_rel_x()
	roof(out, layout.roof_image, scroll, layout.roof_uy)
	roof(out, layout.roof_top_image, scroll, layout.roof_uy - kPiece)
end

return MansionStructure
