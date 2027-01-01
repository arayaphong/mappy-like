-- The looks that need more than one picture from the atlas: the light of the power burst,
-- the rush of a run on adrenaline, and the arc and the stars of a cat knocked by a door or by the
-- burst (D110, D111, D112).
-- Every picture comes from the age in the command alone, so a pause or a repeat draws the same.
local constants = require "mappy.core.constants"
local adrenaline = require "mappy.world.adrenaline"
local burst = require "mappy.world.burst"
local rules = require "mappy.world.cat_rules"
local atlas = require "generated.atlas_map"
local REF_W, REF_H = constants.kRefW, constants.kRefH
local cos, sin, pi, max, min = math.cos, math.sin, math.pi, math.max, math.min
local M = {}

-- From the floor up to the one above.
local kRoomH = 27.0
-- The values the owner chose in Skill Lab (tools/skill-lab).
local kBlast = 20.0
local kWallW = 34.5
local kFlash, kFlashSec = 0.35, 0.22
local kFadeSec = 0.25
local kSparks = 12
local kLift = 5.0
local kStars, kStarTurnPerSec = 3, 5.0

local kGhosts, kGhostAlpha, kGhostLagSec = 4, 0.55, 0.12
local kTailPx, kTailShare = 44.0, 0.8
local kLines, kDust = 5, 5
local kRushGlow = 0.4
local kBolt, kBoltSec = 0.6, 0.45

local function clamp01(v) return max(0.0, min(1.0, v)) end

local function ease(t)
	local left = 1.0 - t
	return 1.0 - left * left * left
end

-- The same scattered numbers in every picture, 0..1.
local function scatter(i)
	return sin(i * 127.1 + 11.7) * 43758.5453 % 1
end

local function plain(batch, img, x0, y0, x1, y1, flip, alpha)
	batch:quad(x0, y0, x1, y1, img.x, img.y, img.w, img.h, flip, false, 255, 255, 255, 255 * alpha)
end

local function rect(batch, x0, y0, x1, y1, c, alpha)
	batch:quad(x0, y0, x1, y1, atlas.white.x, atlas.white.y, 1, 1, false, false, c.r, c.g, c.b, 255 * alpha)
end

local function wall(batch, center, side, sec, top, bottom)
	local fade = clamp01(1.0 - (sec - burst.kWaveSec) / kFadeSec)
	if fade <= 0 then return end
	local front = center + side * burst.reach(sec, burst.width(center, side))
	local back = front - side * kWallW
	plain(batch, atlas.images["fx/wall"], min(front, back), top, max(front, back), bottom, side < 0, fade)
	for i = 1, kSparks do
		local x = front - side * kWallW * 2.2 * scatter(i)
		if (x - center) * side > 0 then
			local y = top + 1 + (kRoomH - 3) * scatter(i + 40)
			rect(batch, x - 3.5, y, x + 3.5, y + 0.9, i % 2 == 0 and constants.colors.kYellow or constants.colors.kIceWhite,
				fade * 0.8)
		end
	end
end

function M.draw_burst(batch, cmd, offset)
	local sec = max(0.0, cmd.motion_sec + (cmd.motion_held and 0 or offset))
	local center = cmd.rel_x * REF_W
	local bottom = cmd.rel_y * REF_H + 16
	local top = bottom - kRoomH
	if sec < kFlashSec then
		rect(batch, 0, top, REF_W, bottom, constants.colors.kYellow, kFlash * (1.0 - sec / kFlashSec))
	end
	local size = kBlast * ease(clamp01(sec / 0.12)) * clamp01(1.0 - (sec - 0.3) / 0.35)
	local cy, half = (top + bottom) / 2, kRoomH / 2
	if size > 1 then
		local w, h = size * 1.7, min(size * 1.2, half)
		plain(batch, atlas.images["fx/glow"], center - w, cy - h, center + w, cy + h, false, clamp01(1.1 - sec))
	end
	wall(batch, center, -1, sec, top, bottom)
	wall(batch, center, 1, sec, top, bottom)
	if size > 1 then
		local img = atlas.images["fx/blast"]
		for i = 0, 2 do
			local r = size * (i == 0 and 1.0 or i == 1 and 0.72 or 0.45)
			local turn = sec * (i == 0 and 1.4 or i == 1 and -2.0 or 2.0)
			batch:turned_quad(center, cy, r, r * half / kBlast, turn, img.x + 40 * i, img.y, 40, 40)
		end
	end
	return not cmd.motion_held
end

-- Where he is between two steps, how strong the light still is, and how long the tail has grown.
local function rush(cmd, offset)
	if cmd.motion_held then offset = 0 end
	local x, pose = cmd.walk_x, cmd.run_pose_sec
	if cmd.walk_prev_x then
		local part = offset / constants.kSimStepSec
		x = x + (x - cmd.walk_prev_x) * part
		pose = pose + (pose - cmd.walk_prev_sec) * part
	end
	local left = cmd.run_left_sec and max(0.0, cmd.run_left_sec + offset)
	local alpha = left and clamp01(1.0 - left / adrenaline.kFadeSec) or clamp01(cmd.motion_sec * 8.0)
	return x, pose, alpha, min(kTailPx, cmd.run_px)
end

-- What his shadows are drawn with, for the models.
function M.ghosts(cmd, offset)
	local x, pose, alpha, tail = rush(cmd, offset)
	local dir = cmd.flip_h and 1 or -1
	local out = {}
	if alpha <= 0 or tail < 2 then return out end
	for i = 1, kGhosts do
		local gx = x - dir * tail * kTailShare * i / kGhosts
		out[i] = { rel_x = gx / REF_W, rel_y = cmd.rel_y, walk_x = gx, walk_prev_x = gx, motion_held = true,
			motion_sec = max(0.0, pose - i * kGhostLagSec), alpha = kGhostAlpha * (1.0 - i / (kGhosts + 1)) * alpha }
	end
	return out
end

function M.draw_run(batch, cmd, offset)
	local x, _, alpha, tail = rush(cmd, offset)
	local sec = max(0.0, cmd.motion_sec + (cmd.motion_held and 0 or offset))
	local dir = cmd.flip_h and 1 or -1
	local middle, bottom = x + 8, cmd.rel_y * REF_H + 16
	local images = atlas.images
	local beat = math.floor(sec * 20)
	for i = 0, kLines - 1 do
		local w = tail * (0.45 + 0.55 * scatter(i + beat))
		local y = bottom - 2 - 14 * (i + 0.5) / kLines
		local front = middle - dir * (5 + 6 * scatter(i + 3))
		local back = front - dir * w
		plain(batch, images["fx/streak"], min(front, back), y, max(front, back), y + (i % 2 == 1 and 1.1 or 0.7),
			dir < 0, alpha)
	end
	if not cmd.run_left_sec then
		for i = 0, kDust - 1 do
			local q = (sec * 3 + i / kDust) % 1
			local dx, dy, r = middle - dir * (7 + q * 16), bottom - 1 - q * 4 * scatter(i), 1 + q * 2
			plain(batch, images["fx/dust"], dx - r, dy - r, dx + r, min(dy + r, bottom), false, alpha * 0.6 * (1 - q))
		end
		plain(batch, images["fx/rush"], middle - 15, bottom - 20, middle + 15, bottom + 4, false, alpha * kRushGlow)
	end
	if sec < kBoltSec then
		local size = 8 * kBolt * (1.5 - 0.5 * clamp01(sec / 0.1))
		local bx, by = middle + dir * 15, bottom - 20
		plain(batch, images["fx/bolt"], bx - size, by - size, bx + size, by + size, false, clamp01((kBoltSec - sec) / 0.12))
	end
	return not cmd.motion_held
end

local function daze_time(cmd, offset)
	local still = cmd.daze_still or cmd.motion_held
	return max(0.0, cmd.daze_sec + (still and 0 or offset))
end

-- How far above the floor the body is while it flies back.
function M.lift(cmd, offset)
	if not cmd.daze_sec then return 0 end
	local t = daze_time(cmd, offset) / rules.kKnockbackDurationSec
	return t < 1 and kLift * sin(pi * t) or 0
end

function M.draw_stars(batch, cmd, offset)
	local sec = daze_time(cmd, offset)
	local x = cmd.rel_x * REF_W + 8
	-- Goro lands sitting up, so his stars turn higher.
	local y = cmd.rel_y * REF_H + (cmd.goro_act and -2 or 1) - M.lift(cmd, offset)
	local img = atlas.images["fx/stars"]
	for i = 0, kStars - 1 do
		local a = sec * kStarTurnPerSec + i * 2 * pi / kStars
		local sx, sy = x + 8 * cos(a), y + 2.4 * sin(a)
		batch:quad(sx - 2, sy - 2, sx + 2, sy + 2, img.x + 4 * (i % 2), img.y, 4, 4, false, false, 255, 255, 255, 255)
	end
end

return M
