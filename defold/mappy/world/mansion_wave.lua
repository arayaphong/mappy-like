-- Power Door wave interactions with the mansion. The beam owns its motion and score sign.
local M = {}

function M.microwave_busy(world)
	local beam = world.microwave_
	return beam:is_active() or beam:is_score_active()
end

-- The sign appears one step before its points reach the HUD, even during a wait.
function M.pay_pending(world)
	if world.deferred_wave_points_ > 0 then
		world:award_points(world.deferred_wave_points_)
		world.deferred_wave_points_ = 0
	end
end

function M.advance(world, dt_sec, fixed_camera)
	if not world:microwave_busy() then return end
	local scroll = fixed_camera and world.camera_:scroll_px() or world:scroll_after_mappy_px()
	return world.microwave_:update(dt_sec, scroll, world.wave_events_)
end

local function queue_carried(world, goro, slot)
	for _, cat in ipairs(world.cats_) do
		if cat:is_live_ai() and cat:is_goro() == goro and cat:is_wave_carried() then
			cat:enter_chimney_wait(slot, world.chimney_timer_)
			slot = slot + 1
		end
	end
	return slot
end

-- A door can fire after advance. Check the new beam against the current view
-- before the camera follows the player, even if there was no previous beam.
function M.resolve_microwave(world, events)
	local beam = world.microwave_
	local scroll = world.camera_:scroll_px()
	if beam:is_active() then
		for _, cat in ipairs(world.cats_) do
			if cat:is_active() and not cat:is_swept()
				and beam:hits_cat(cat:wx(), cat:uy(), scroll, cat:is_live_ai()) then
				cat:sweep_by_microwave(beam:dir(), beam:speed_px_per_sec())
			end
		end
	end
	if not (events and events.beam_finished) then return end

	world:queue_sfx("stop:sfx_microwave")
	-- Preserve spawn order within each group. Scripted cats never score.
	local meowkies = queue_carried(world, false, 0)
	local total = queue_carried(world, true, meowkies)
	if total > 0 then
		local points = beam:start_score_popup(total, total > meowkies, scroll)
		world.deferred_wave_points_ = world.deferred_wave_points_ + points
	end
end

-- During death and round clear the camera and ordinary walkers stay still.
function M.step_only(world, dt_sec)
	M.pay_pending(world)
	local events = M.advance(world, dt_sec, true)
	local mappy = world.mappy_
	local ctx = world:make_cat_ctx(dt_sec, mappy:thrown_dir(), mappy:thrown_lead_wx(), 0.0, world.cat_ctx_)
	ctx.chimney_timer = world.chimney_timer_
	for _, cat in ipairs(world.cats_) do
		if cat:is_live_ai() and (cat:is_wave_carried() or cat:is_chimney_waiting()) then
			cat:update_live(dt_sec, ctx)
		end
	end
	world.mappy_caught_ = ctx.mappy_caught_out
	world:resolve_microwave(events)
end

return M
