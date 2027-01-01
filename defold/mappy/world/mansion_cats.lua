-- Cat movement and the one-step chance to escape a catch in the mansion.
local ways = require "mappy.world.ways_out"
local adrenaline = require "mappy.world.adrenaline"
local M = {}
local floor, abs = math.floor, math.abs
local kGoroSurprisePoints = 1000

-- The world reuses its context across active play, wave waits and GAME OVER.
-- Reset all inputs and outputs here. Callers that omit ctx own a fresh table.
function M.make_cat_ctx(world, dt_sec, thrown_dir, thrown_lead_wx, catch_wx, ctx)
	local mappy = world.mappy_
	ctx = ctx or {}
	ctx.layout = world.layout_
	ctx.doors = world.doors_
	ctx.trampolines = world.trampolines_
	ctx.items = world.items_:items()
	ctx.mappy_wx = mappy:wx()
	ctx.mappy_uy = mappy:uy()
	ctx.mappy_in_air = mappy:in_shaft_for_cats()
	ctx.mappy_shaft_lead_uy = mappy:shaft_lead_uy(dt_sec, world.layout_, world.trampolines_)
	ctx.mappy_caught_out = world.mappy_caught_
	ctx.door_knock_bonus_out = 0
	ctx.goro_surprise_bonus_out = 0
	ctx.mappy_thrown_dir = thrown_dir
	ctx.mappy_thrown_lead_wx = thrown_lead_wx
	ctx.mappy_catch_wx = catch_wx
	ctx.mappy_took_rise_aim = false
	ctx.runaway = adrenaline.is_running(world) and world.run_ or nil
	ctx.caught_by_cat = false
	ctx.caught_cat_wx = 0.0
	ctx.caught_cat_uy = 0.0
	ctx.side_choices = world.side_choices_
	ctx.chimney_timer = nil
	return ctx
end

function M.take_grace_step(world)
	if not world.mappy_caught_ or world.catch_grace_steps_ <= 0 then return false end
	world.catch_grace_steps_ = world.catch_grace_steps_ - 1
	return true
end

-- Test the original contact point after Mappy moves, before the cats move again.
function M.recheck_catch(world, pressed_thrown_dir)
	if not world.catch_recheck_ then return end
	world.catch_recheck_ = false
	local mappy = world.mappy_
	local stands = pressed_thrown_dir == 0
		and floor(mappy:uy() + 1e-6) == world.catch_cat_uy_
		and abs(world.catch_cat_wx_ - floor(mappy:wx() + 1e-6)) <= 4.0
	if not stands then world:clear_catch() end
end

function M.prepare_step(world, dt_sec, pressed_thrown_dir, floor_start_wx)
	local mappy = world.mappy_
	local catch_wx = mappy:wx()
	-- Only project the next step when both ends of this move are on a floor.
	if world.catch_grace_enabled_ and floor_start_wx and mappy:is_on_floor() then
		catch_wx = 2.0 * catch_wx - floor_start_wx
	end
	local ctx = world:make_cat_ctx(dt_sec,
		pressed_thrown_dir ~= 0 and pressed_thrown_dir or mappy:thrown_dir(),
		pressed_thrown_dir ~= 0 and mappy:wx() or mappy:thrown_lead_wx(),
		catch_wx, world.cat_ctx_)
	ctx.mappy_took_rise_aim = mappy:took_rise_aim_now()
	ctx.chimney_timer = world.chimney_timer_
	return ctx
end

local function update_group(cats, dt_sec, ctx, goro)
	for _, cat in ipairs(cats) do
		if cat:is_goro() == goro then
			if cat:is_live_ai() then
				cat:update_live(dt_sec, ctx)
			else
				cat:update_scripted(dt_sec)
			end
		end
	end
end

function M.step(world, dt_sec, ctx, parked)
	local was_caught = world.mappy_caught_
	if not parked then
		-- Meowkies move first. The last contact sets the point to recheck.
		update_group(world.cats_, dt_sec, ctx, false)
		update_group(world.cats_, dt_sec, ctx, true)
	end
	world.mappy_caught_ = ctx.mappy_caught_out
	world:add_door_knock_bonus(world.pending_cat_knock_bonus_)
	world.pending_cat_knock_bonus_ = ctx.door_knock_bonus_out
	if ctx.goro_surprise_bonus_out > 0 then
		world:award_points(kGoroSurprisePoints * ctx.goro_surprise_bonus_out)
	end

	-- Gosenzo still moves when a wave parks the cats. Only a cat grants grace.
	local mappy = world.mappy_
	world.mappy_caught_ = world.gosenzo_:update(dt_sec, world.layout_, world.doors_, world.trampolines_,
		mappy:wx(), mappy:uy(), not mappy:is_on_floor(), world.mappy_caught_)
	if was_caught or not world.mappy_caught_ then return end
	world.catch_trap_tail_pending_ = true
	world.caught_by_cat_ = ctx.caught_by_cat
	ways.note_sides(world)
	if world.catch_grace_enabled_ and ctx.caught_by_cat then
		world.catch_grace_steps_ = 1
		world.catch_recheck_ = true
		world.catch_cat_wx_ = ctx.caught_cat_wx
		world.catch_cat_uy_ = ctx.caught_cat_uy
	end
end

function M.step_game_over(world, dt_sec)
	local mappy = world.mappy_
	local ctx = world:make_cat_ctx(dt_sec, mappy:thrown_dir(), mappy:thrown_lead_wx(), mappy:wx(), world.cat_ctx_)
	ctx.chimney_timer = world.chimney_timer_
	for _, tr in ipairs(world.trampolines_) do
		tr:apply_pending_claim()
	end
	for _, cat in ipairs(world.cats_) do
		cat:update_game_over(dt_sec, ctx)
	end
	world.mappy_caught_ = ctx.mappy_caught_out
end

return M
