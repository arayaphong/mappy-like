-- Sample character poses without advancing the simulation or modifying commands.
local numeric = require "mappy.support.numeric"
local constants = require "mappy.core.constants"
local lround = numeric.lround
local REF_W, REF_H = constants.kRefW, constants.kRefH
local mappy_clips = require "generated.mappy_clips"
local goro_clips = require "generated.goro_clips"
local meowky_clips = require "generated.meowky_clips"
local Effects = require "main.renderer.effects"

local Actors = {}

-- Drive the model with the same clock as the simulation. A zero playback
-- rate keeps the exact pose on pause, seeks and repeated display refreshes.
local function pose_model(offset, rig, cmd, act, clip, loop, flip, floor_offset)
	local t = cmd.motion_sec
	local walk_offset = 0
	if not cmd.motion_held then
		if cmd.walk_prev_sec then
			walk_offset = offset / constants.kSimStepSec
			t = t + (t - cmd.walk_prev_sec) * walk_offset
		else
			t = t + offset * (cmd.motion_rate or 1)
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
	local y = lround(cmd.rel_y * REF_H) + 16 + floor_offset - Effects.lift(cmd, offset)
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

function Actors.draw_player(player, cmd, offset)
	local act = cmd.mappy_act
	-- The seated M06 clip shares the same ground plane as the walking boots.
	pose_model(offset, player, cmd, act, mappy_clips[act], act <= 3, cmd.flip_h, 0)
end

function Actors.draw_goro(goro, cmd, offset)
	local act = cmd.goro_act
	-- Use the original visibility steps for recovery, including shorter stuns.
	if act == 5 and cmd.frame_index == 9 then return false end
	pose_model(offset, goro, cmd, act, goro_clips[act], act <= 3 or act == 6, cmd.goro_right, 0)
	return true
end

-- All visible Meowkies form one run after the items and Goro. Each has
-- its own animation cursor and depth range, even when two cats overlap.
function Actors.draw_meowky(pool, cmd, offset)
	if cmd.frame_index == 9 or cmd.frame_index == 10 then return false end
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
	pose_model(offset, rig, cmd, act, meowky_clips[act], act <= 2, cmd.meowky_right, cmd.meowky_floor_offset or 0)
	return true
end

-- Act Lab: a full spin takes 16 steps, with the two faces upright. The
-- airborne coin turns on its side and rocks between 60 and 90 degrees.
function Actors.draw_gosenzo(coin, cmd, offset)
	local act = cmd.gosenzo_act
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
			t = t + offset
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
end

-- The shadows behind a run on adrenaline, the nearest first. Each shows the stride of a moment ago.
function Actors.draw_ghosts(pool, cmd, offset)
	for i, ghost in ipairs(Effects.ghosts(cmd, offset)) do
		pool.used = i
		local rig = pool[i]
		if not rig then
			local id = factory.create("#ghost", vmath.vector3(0, 0, -(i - 1) * 20))
			rig = { url = msg.url(nil, id, "ghost") }
			pool[i] = rig
		elseif rig.disabled then
			msg.post(rig.url, "enable")
			rig.disabled = false
		end
		pose_model(0, rig, ghost, 2, mappy_clips[2], true, cmd.flip_h, 0)
		if rig.alpha ~= ghost.alpha then
			go.set(rig.url, "ghost", vmath.vector4(1.5, 1.5, 1.5, ghost.alpha))
			rig.alpha = ghost.alpha
		end
	end
	return pool.used > 0
end

-- Hide only the pooled models which stopped being visible on this refresh.
function Actors.retire(pool, previous)
	for i = pool.used + 1, previous do
		msg.post(pool[i].url, "disable")
		pool[i].disabled = true
	end
end

return Actors
