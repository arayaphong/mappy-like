-- The world calls these at distinct points in the player and enemy updates.
-- Bells and trap landings share the same delayed score signs.
local constants = require "mappy.core.constants"
local Bell = require "mappy.world.bell"
local TrapFloor = require "mappy.world.trap_floor"

local kSimStepSec, kTimeEpsilon = constants.kSimStepSec, constants.kTimeEpsilon
local floor, min = math.floor, math.min
local kGoroBellPoints, kStunPoints = 1000, 300
local kStunSignSteps, kStunSignOffset, kStunSignSideWx = 30, 16.0, 129.0
local kTrapDropPx = 32.0
local kMappyFootRight, kMappyFootLeft = 4.0, 13.0
local kCatFootRight, kCatFootLeft = 2.0, 11.0
local kCoinFootRight, kCoinFootLeft = 3.0, 12.0

local M = {}

function M.load(world, layout)
	world.bells_, world.trap_floors_, world.stun_signs_ = {}, {}, {}
	world.bell_step_sec_, world.trap_step_sec_ = 0.0, 0.0
	for i, def in ipairs(layout.bells) do
		world.bells_[i] = Bell.new(def)
	end
	for i, def in ipairs(layout.trap_floors) do
		world.trap_floors_[i] = TrapFloor.new(def)
	end
end

-- A lost life clears pending scores but preserves fallen bells and open panels.
function M.reset_for_respawn(world)
	for _, trap in ipairs(world.trap_floors_) do
		trap:redraw()
	end
	world.stun_signs_ = {}
end

local function add_sign(world, cat, goro)
	local signs = world.stun_signs_
	local x = floor(cat:wx() + 1e-6)
	signs[#signs + 1] = {
		goro = goro,
		wx = x + (x <= kStunSignSideWx and kStunSignOffset or -kStunSignOffset),
		uy = floor(cat:uy() + 1e-6),
		age_steps = 0,
	}
end

local function advance_signs(world)
	-- Pay on the first visible step, then compact in place in hit order.
	local signs, kept = world.stun_signs_, 0
	for i, sign in ipairs(signs) do
		sign.age_steps = sign.age_steps + 1
		if sign.age_steps == 1 and world.hud_.score_enabled then
			world:award_points(sign.goro and kGoroBellPoints or kStunPoints)
			world:queue_sfx("sfx_door")
		end
		if sign.age_steps <= kStunSignSteps then
			kept = kept + 1
			if kept ~= i then signs[kept] = sign end
		end
	end
	for i = #signs, kept + 1, -1 do signs[i] = nil end
end

local function hit_cats(world, bell, goro)
	for _, cat in ipairs(world.cats_) do
		if cat:is_goro() == goro and bell:hits(cat:wx(), cat:uy()) and cat:hit_by_bell() then
			add_sign(world, cat, goro)
		end
	end
end

function M.step_bells(world, dt_sec, swing_only)
	-- Keep this clock running even in rounds with traps but no bells.
	world.bell_step_sec_ = world.bell_step_sec_ + dt_sec
	while world.bell_step_sec_ + kTimeEpsilon >= kSimStepSec do
		world.bell_step_sec_ = world.bell_step_sec_ - kSimStepSec
		if #world.stun_signs_ > 0 then advance_signs(world) end
		for _, bell in ipairs(world.bells_) do
			if swing_only then
				bell:step()
			else
				bell:step(world.mappy_:wx(), world.mappy_:uy())
				if bell:state() == "falling" then
					-- Goro scores first even when a Meowky spawned earlier.
					hit_cats(world, bell, true)
					hit_cats(world, bell, false)
				end
			end
		end
	end
end

function M.trap_hole_at(world, foot_col, floor_uy)
	for _, trap in ipairs(world.trap_floors_) do
		if trap:is_hole_at(foot_col, floor_uy) then return trap end
	end
	return nil
end

local function drop_through_hole(world, actor, col)
	local hole = world:trap_hole_at(col, actor:uy())
	if not hole then return false end
	actor:begin_trap_fall(min(world.layout_.bottom_floor_uy, hole:floor_uy() + kTrapDropPx))
	return true
end

function M.check_mappy_on_trap_floors(world)
	local traps, player = world.trap_floors_, world.mappy_
	if #traps == 0 or player:walk_dir() == 0 then return end
	local col = TrapFloor.foot_column(player:wx(), player:walk_dir(), kMappyFootRight, kMappyFootLeft)
	if drop_through_hole(world, player, col) then return end

	for _, trap in ipairs(traps) do
		local mark = trap:panel_mask(col, player:uy())
		if mark ~= 0 then
			trap:add_mark(mark)
			return
		end
	end
	-- Resolve only after leaving the panels. The first trap keeps a
	-- partial mark, while the second loses it if the crossing is incomplete.
	if traps[1]:fully_marked() then
		traps[1]:open()
	elseif traps[2] then
		if traps[2]:fully_marked() then
			traps[2]:open()
		else
			traps[2]:clear_marks()
		end
	end
end

local function check_walker(world, actor, right_offset, left_offset)
	if actor:is_walking() then
		local col = TrapFloor.foot_column(actor:wx(), actor:move_dir(), right_offset, left_offset)
		drop_through_hole(world, actor, col)
	end
end

function M.check_walkers_on_trap_floors(world)
	if #world.trap_floors_ == 0 then return end
	for _, cat in ipairs(world.cats_) do
		check_walker(world, cat, kCatFootRight, kCatFootLeft)
		if cat:take_trap_landing() then add_sign(world, cat, false) end
	end
	check_walker(world, world.gosenzo_, kCoinFootRight, kCoinFootLeft)
end

function M.step_traps_once(world)
	for _, trap in ipairs(world.trap_floors_) do trap:step() end
end

function M.step_trap_floor_timers(world, dt_sec)
	if #world.trap_floors_ == 0 then return end
	world.trap_step_sec_ = world.trap_step_sec_ + dt_sec
	while world.trap_step_sec_ + kTimeEpsilon >= kSimStepSec do
		world.trap_step_sec_ = world.trap_step_sec_ - kSimStepSec
		M.step_traps_once(world)
	end
end

return M
