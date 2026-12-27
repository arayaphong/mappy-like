-- Shared mansion simulation. Door and cat methods use zero-based indices.

local event_queue = require "mappy.core.event_queue"
local hud_mod = require "mappy.core.hud"
local draw = require "mappy.world.mansion_draw"
local doors = require "mappy.world.mansion_doors"
local hazards = require "mappy.world.mansion_hazards"
local mansion_layout = require "mappy.world.mansion_layout"
local MansionStructure = require "mappy.world.mansion_structure"
local round_difficulty = require "mappy.world.round_difficulty"
local Camera = require "mappy.world.camera"
local door_mod = require "mappy.world.door"
local trampoline_mod = require "mappy.world.trampoline"
local MicrowaveBeam = require "mappy.world.microwave"
local ItemSystem = require "mappy.world.item_system"
local MappyActor = require "mappy.world.mappy_actor"
local CatActor = require "mappy.world.cat_actor"
local GosenzoActor = require "mappy.world.gosenzo_actor"

local floor, abs = math.floor, math.abs
local DoorTimer, ChimneyTimer = door_mod.DoorTimer, door_mod.ChimneyTimer
local Trampoline = trampoline_mod.Trampoline

local kGoroSurprisePoints = 1000
local kTrampolineLandPoints = 10

local function push(list, v)
	list[#list + 1] = v
end

local MansionWorld = {}
MansionWorld.__index = MansionWorld
MansionWorld.emit_draw = draw.emit_draw
MansionWorld.emit_cats = draw.emit_cats
MansionWorld.open_door = doors.open_door
MansionWorld.press_door = doors.press_door
MansionWorld.door_for_press = doors.door_for_press
MansionWorld.knock_cats_at_door = doors.knock_cats_at_door
MansionWorld.add_door_knock_bonus = doors.add_door_knock_bonus
MansionWorld.step_bells = hazards.step_bells
MansionWorld.trap_hole_at = hazards.trap_hole_at
MansionWorld.check_mappy_on_trap_floors = hazards.check_mappy_on_trap_floors
MansionWorld.check_walkers_on_trap_floors = hazards.check_walkers_on_trap_floors
MansionWorld.step_trap_floor_timers = hazards.step_trap_floor_timers

function MansionWorld.new(side_choices)
	local layout = mansion_layout.mansion_layout()
	local w = setmetatable({
		catch_recheck_ = false,
		catch_cat_wx_ = 0.0,
		catch_cat_uy_ = 0.0,
		pending_cat_knock_bonus_ = 0,
		layout_ = layout,
		structure_ = MansionStructure.new(layout),
		difficulty_ = round_difficulty.make_round_difficulty(1),
		camera_ = Camera.new(),
		mappy_ = MappyActor.new(),
		cats_ = {},
		gosenzo_ = GosenzoActor.new(),
		door_timer_ = DoorTimer.new(),
		chimney_timer_ = ChimneyTimer.new(),
		doors_ = {},
		door_events_ = {},
		trampolines_ = {},
		microwave_ = MicrowaveBeam.new(),
		items_ = ItemSystem.new(),
		hud_ = hud_mod.hud_state(),
		side_choices_ = side_choices,
		demo_cat_script_ = nil,
		mappy_caught_ = false,
		items_shown_ = true,
		catch_grace_enabled_ = false,
		catch_grace_steps_ = 0,
		mappy_only_sprites_ = false,
		entry_doorway_open_ = false,
		frozen_ = false,
		catch_trap_tail_pending_ = false,
		mappy_moves_while_frozen_ = false,
		mappy_holds_one_step_ = false,
		trampoline_task_on_ = true,
		pending_sfx_ = {},
		deferred_wave_points_ = 0,
	}, MansionWorld)
	hazards.load(w, layout)
	return w
end

function MansionWorld:load(layout)
	self.layout_ = mansion_layout.copy_layout(layout)
	self.structure_ = MansionStructure.new(self.layout_)
	local l = self.layout_
	self.difficulty_ = round_difficulty.make_round_difficulty(1)
	self.camera_:reset(l.max_scroll_px)
	self.mappy_:reset()
	self.cats_ = {}
	self.gosenzo_:reset()
	self.trampolines_ = {}
	self.microwave_:reset()
	self.hud_ = hud_mod.hud_state()
	self:clear_catch()
	-- A fresh layout must not inherit a respawn or unpaid hits from the old one.
	self.items_shown_ = true
	self.pending_cat_knock_bonus_ = 0
	self.deferred_wave_points_ = 0
	self.mappy_only_sprites_ = false
	self.entry_doorway_open_ = false
	self.frozen_ = false
	self.mappy_moves_while_frozen_ = false
	self.mappy_holds_one_step_ = false
	self.pending_sfx_ = {}

	doors.load(self)
	for _, s in ipairs(l.shafts) do
		push(self.trampolines_, Trampoline.new(s.tramp_wx, s.tramp_uy, s.tramp_w))
	end
	self.items_:load(l.items)
	hazards.load(self, l)
end

function MansionWorld:reset_for_respawn()
	local l = self.layout_
	self.camera_:reset(l.max_scroll_px)
	self.pending_cat_knock_bonus_ = 0
	self.mappy_:reset()
	self.cats_ = {}
	self.gosenzo_:reset()
	self.trampolines_ = {}
	self.microwave_:reset()
	self:apply_difficulty(self.difficulty_)
	self:clear_catch()
	self.mappy_only_sprites_ = false
	self.entry_doorway_open_ = false
	self.frozen_ = false
	self.mappy_moves_while_frozen_ = false
	self.mappy_holds_one_step_ = false
	self.pending_sfx_ = {}

	doors.load(self, self.doors_)
	for _, s in ipairs(l.shafts) do
		push(self.trampolines_, Trampoline.new(s.tramp_wx, s.tramp_uy, s.tramp_w))
	end
	hazards.reset_for_respawn(self)
	self.items_:clear_popups_for_respawn()
	self.items_:set_visible(true)
end

function MansionWorld:apply_difficulty(difficulty)
	self.difficulty_ = difficulty
	self.mappy_:set_speeds(difficulty.mappy_walk_speed_px_per_sec, difficulty.mappy_shaft_speed_px_per_sec)
	self.microwave_:set_speed(difficulty.microwave_speed_px_per_sec)
end

function MansionWorld:set_demo_cat_script(script) self.demo_cat_script_ = script end
function MansionWorld:set_frozen(frozen) self.frozen_ = frozen end
function MansionWorld:is_frozen() return self.frozen_ end
function MansionWorld:reset_timers()
	self.door_timer_:reset()
	self.chimney_timer_:reset()
end
function MansionWorld:advance_timers(dt_sec)
	-- Save the actual panel position before the shared clock changes its phase.
	for _, door in ipairs(self.doors_) do
		door:remember_swing()
	end
	self.door_timer_:advance(dt_sec)
	self.chimney_timer_:advance(dt_sec)
end
function MansionWorld:door_timer() return self.door_timer_ end
function MansionWorld:chimney_timer() return self.chimney_timer_ end
function MansionWorld:queue_sfx(name) push(self.pending_sfx_, name) end
function MansionWorld:camera() return self.camera_ end
function MansionWorld:mappy() return self.mappy_ end
function MansionWorld:cats() return self.cats_ end
function MansionWorld:gosenzo() return self.gosenzo_ end
function MansionWorld:microwave() return self.microwave_ end
function MansionWorld:doors() return self.doors_ end
function MansionWorld:trampolines() return self.trampolines_ end
function MansionWorld:bells() return self.bells_ end
function MansionWorld:trap_floors() return self.trap_floors_ end
function MansionWorld:items() return self.items_ end
function MansionWorld:layout() return self.layout_ end
function MansionWorld:hud() return self.hud_ end
function MansionWorld:set_hud(h) self.hud_ = h end
function MansionWorld:clear_catch()
	self.mappy_caught_ = false
	self.catch_trap_tail_pending_ = false
	self.catch_grace_steps_ = 0
	self.catch_recheck_ = false
end

function MansionWorld:is_mappy_caught() return self.mappy_caught_ end
function MansionWorld:freeze_after_mappy_step()
	self.frozen_ = true
	self.mappy_moves_while_frozen_ = true
end
function MansionWorld:unfreeze_before_mappy_step()
	self.frozen_ = false
	self.mappy_holds_one_step_ = true
end
function MansionWorld:set_catch_grace(on) self.catch_grace_enabled_ = on end
function MansionWorld:is_catch_settled() return self.mappy_caught_ and self.catch_grace_steps_ == 0 end
function MansionWorld:set_items_shown(shown) self.items_shown_ = shown end
function MansionWorld:set_mappy_only_sprites(only) self.mappy_only_sprites_ = only end
function MansionWorld:set_entry_doorway_open(open)
	self.entry_doorway_open_ = open
	self.mappy_:set_entry_ledge_enabled(open)
end
function MansionWorld:set_trampoline_task(on) self.trampoline_task_on_ = on end
function MansionWorld:trampoline_task_on() return self.trampoline_task_on_ end
function MansionWorld:microwave_busy()
	return self.microwave_:is_active() or self.microwave_:is_score_active()
end

function MansionWorld:reset_trampolines()
	for _, tr in ipairs(self.trampolines_) do
		tr:reset_round()
	end
end

function MansionWorld:spawn_hurry_reinforcements()
	local d = self.difficulty_
	for _, cat in ipairs(self.cats_) do
		if not cat:is_goro() then
			cat:boost_walk_speed(d.meowky_hurry_boost_px_per_sec)
		end
	end
	local boosted_walk = d.meowky_walk_speed_px_per_sec + d.meowky_hurry_boost_px_per_sec
	local next_slot = 0
	for _, cat in ipairs(self.cats_) do
		if not cat:is_goro() then
			next_slot = next_slot + 1
		end
	end
	for slot = 0, 1 do
		local cat = CatActor.new()
		cat:spawn_live("meowky", "roamer", 221.0, 16.0, -1, 1)
		cat:configure_tuning(boosted_walk, d.meowky_shaft_speed_px_per_sec, d.stun_and_hide_sec)
		cat:enter_chimney_wait(slot, self.chimney_timer_, false)
		cat:set_ai_slot(next_slot + slot)
		push(self.cats_, cat)
	end
end

function MansionWorld:spawn_gosenzo()
	self.gosenzo_:spawn(220.0, 16.0, self.difficulty_.gosenzo_walk_speed_px_per_sec,
		self.difficulty_.gosenzo_shaft_speed_px_per_sec)
end

function MansionWorld:spawn_cat(kind, wx, uy, facing_right)
	local cat = CatActor.new()
	cat:spawn(kind, wx, uy, facing_right)
	push(self.cats_, cat)
	return #self.cats_ - 1
end

function MansionWorld:spawn_live_cat(kind, role, wx, uy, initial_hdir, initial_vdir)
	local cat = CatActor.new()
	cat:spawn_live(kind, role, wx, uy, initial_hdir, initial_vdir or 1)
	local d = self.difficulty_
	if kind == "goro" then
		cat:configure_tuning(d.goro_walk_speed_px_per_sec, d.goro_shaft_speed_px_per_sec, d.stun_and_hide_sec)
	else
		cat:configure_tuning(d.meowky_walk_speed_px_per_sec, d.meowky_shaft_speed_px_per_sec, d.stun_and_hide_sec)
	end
	push(self.cats_, cat)
	return #self.cats_ - 1
end

function MansionWorld:award_points(points)
	if hud_mod.add_score(self.hud_, points) then
		push(self.pending_sfx_, "sfx_extra_life")
	end
end

function MansionWorld:settle_after_catch()
	local catch_tail = self.catch_trap_tail_pending_
	for _, tr in ipairs(self.trampolines_) do
		if tr:apply_pending_claim() or catch_tail then
			tr:task_step()
		end
	end
	if self.catch_trap_tail_pending_ then
		self.catch_trap_tail_pending_ = false
		hazards.step_traps_once(self)
	end
end

function MansionWorld:step_item_popups_only(dt_sec)
	self.items_:step(dt_sec, self.mappy_:wx(), self.mappy_:uy(), false, self.hud_, self.pending_sfx_)
	self.items_:step_badge_colour(dt_sec, self.camera_)
end

-- The cats' live context (CatActor::LiveUpdateContext). Out fields start at the C++ values
-- of the referenced locals; the caller reads them back.
function MansionWorld:make_cat_ctx(dt_sec, thrown_dir, thrown_lead_wx, catch_wx)
	local mappy = self.mappy_
	return {
		layout = self.layout_,
		doors = self.doors_,
		trampolines = self.trampolines_,
		items = self.items_:items(),
		mappy_wx = mappy:wx(),
		mappy_uy = mappy:uy(),
		mappy_in_air = mappy:in_shaft_for_cats(),
		mappy_shaft_lead_uy = mappy:shaft_lead_uy(dt_sec, self.layout_, self.trampolines_),
		mappy_caught_out = self.mappy_caught_,
		door_knock_bonus_out = 0,
		goro_surprise_bonus_out = 0,
		mappy_thrown_dir = thrown_dir,
		mappy_thrown_lead_wx = thrown_lead_wx,
		mappy_catch_wx = catch_wx,
		mappy_took_rise_aim = false,
		caught_by_cat = false,
		caught_cat_wx = 0.0,
		caught_cat_uy = 0.0,
		side_choices = self.side_choices_,
		demo_cat_script = nil,
		chimney_timer = nil,
	}
end

function MansionWorld:step_game_over(dt_sec)
	local mappy = self.mappy_
	local ctx = self:make_cat_ctx(dt_sec, mappy:thrown_dir(), mappy:thrown_lead_wx(), mappy:wx())
	ctx.chimney_timer = self.chimney_timer_
	for _, tr in ipairs(self.trampolines_) do
		tr:apply_pending_claim()
	end
	for _, cat in ipairs(self.cats_) do
		cat:update_game_over(dt_sec, ctx)
	end
	self.mappy_caught_ = ctx.mappy_caught_out
end

function MansionWorld:step(dt_sec, input)
	if dt_sec <= 0.0 then
		return
	end
	if self.deferred_wave_points_ > 0 then
		self:award_points(self.deferred_wave_points_)
		self.deferred_wave_points_ = 0
	end
	for _, tr in ipairs(self.trampolines_) do
		tr:apply_pending_claim()
	end

	local in_catch_grace = self.mappy_caught_ and self.catch_grace_steps_ > 0
	if in_catch_grace then
		self.catch_grace_steps_ = self.catch_grace_steps_ - 1
	end
	local halted = self.mappy_caught_ and not in_catch_grace
	local mappy = self.mappy_

	if self.frozen_ and self.mappy_moves_while_frozen_ and not self.mappy_caught_ then
		self.mappy_moves_while_frozen_ = false
		mappy:update(dt_sec, input, self.layout_, self.doors_, self.trampolines_, self.pending_sfx_)
	end
	if self.frozen_ or halted then
		doors.step_flash(self, dt_sec)
		if self.frozen_ and not self.mappy_caught_ then
			self:step_bells(dt_sec, true)
			if self.trampoline_task_on_ then
				for _, tr in ipairs(self.trampolines_) do
					if tr:task_step() then
						push(self.pending_sfx_, "sfx_trampoline")
					end
				end
			end
			self:follow_mappy()
		end
		return
	end

	local pressed_facing_right = mappy:facing_right()
	local mappy_wx_before = mappy:wx()
	local mappy_walked_on_floor = mappy:is_on_floor()
	if self.mappy_holds_one_step_ then
		self.mappy_holds_one_step_ = false
	else
		mappy:update(dt_sec, input, self.layout_, self.doors_, self.trampolines_, self.pending_sfx_)
	end
	if mappy:landed_on_trampoline() then
		self:award_points(kTrampolineLandPoints)
	end
	self:check_mappy_on_trap_floors()
	-- Cats see the predicted throw before the actual press, including the catch grace step.
	local pressed_thrown_dir = input.action_door and doors.predict_knock(self, pressed_facing_right) or 0

	if in_catch_grace and self.catch_recheck_ then
		self.catch_recheck_ = false
		local stands = pressed_thrown_dir == 0
			and floor(mappy:uy() + 1e-6) == self.catch_cat_uy_
			and abs(self.catch_cat_wx_ - floor(mappy:wx() + 1e-6)) <= 4.0
		if not stands then
			self.mappy_caught_ = false
			self.catch_grace_steps_ = 0
			self.catch_trap_tail_pending_ = false
		end
	end
	local caught_before_cats = self.mappy_caught_
	local cats_parked = self.mappy_caught_ and in_catch_grace and self:microwave_busy()
	doors.step_flash(self, dt_sec)
	local fell_out = mappy:fell_through()
	local mw_res = self.microwave_:update(dt_sec, self:scroll_after_mappy_px())

	local catch_wx
	if self.catch_grace_enabled_ and mappy_walked_on_floor and mappy:is_on_floor() then
		catch_wx = 2.0 * mappy:wx() - mappy_wx_before
	else
		catch_wx = mappy:wx()
	end
	local ctx = self:make_cat_ctx(dt_sec,
		pressed_thrown_dir ~= 0 and pressed_thrown_dir or mappy:thrown_dir(),
		pressed_thrown_dir ~= 0 and mappy:wx() or mappy:thrown_lead_wx(),
		catch_wx)
	ctx.mappy_took_rise_aim = mappy:took_rise_aim_now()
	ctx.demo_cat_script = self.demo_cat_script_
	ctx.chimney_timer = self.chimney_timer_
	local function update_cat(cat)
		if cat:is_live_ai() then
			cat:update_live(dt_sec, ctx)
		else
			cat:update_scripted(dt_sec)
		end
	end
	self:step_bells(dt_sec, false)
	for _, cat in ipairs(self.cats_) do
		if not cat:is_goro() and not cats_parked then
			update_cat(cat)
		end
	end
	for _, cat in ipairs(self.cats_) do
		if cat:is_goro() and not cats_parked then
			update_cat(cat)
		end
	end
	self.mappy_caught_ = ctx.mappy_caught_out
	self:add_door_knock_bonus(self.pending_cat_knock_bonus_)
	self.pending_cat_knock_bonus_ = ctx.door_knock_bonus_out
	if ctx.goro_surprise_bonus_out > 0 then
		self:award_points(kGoroSurprisePoints * ctx.goro_surprise_bonus_out)
	end
	self.mappy_caught_ = self.gosenzo_:update(dt_sec, self.layout_, self.doors_, self.trampolines_,
		mappy:wx(), mappy:uy(), not mappy:is_on_floor(), self.mappy_caught_)
	if not caught_before_cats and self.mappy_caught_ and self.catch_grace_enabled_ and ctx.caught_by_cat then
		self.catch_grace_steps_ = 1
		self.catch_recheck_ = true
		self.catch_cat_wx_ = ctx.caught_cat_wx
		self.catch_cat_uy_ = ctx.caught_cat_uy
	end
	if not caught_before_cats and self.mappy_caught_ then
		self.catch_trap_tail_pending_ = true
	end
	self:check_walkers_on_trap_floors()
	self:step_trap_floor_timers(dt_sec)

	for _, tr in ipairs(self.trampolines_) do
		if self.trampoline_task_on_ then
			if tr:task_step() then
				push(self.pending_sfx_, "sfx_trampoline")
			end
		end
	end

	if input.action_door then doors.apply_press(self, pressed_facing_right) end
	doors.step(self, dt_sec)
	self:resolve_microwave(mw_res)

	self.items_:step(dt_sec, mappy:wx(), mappy:uy(), mappy:is_on_floor(), self.hud_, self.pending_sfx_)
	self.items_:step_badge_colour(dt_sec, self.camera_)
	self:follow_mappy()
	if fell_out then
		self.mappy_caught_ = true
	end
end

function MansionWorld:scroll_after_mappy_px()
	local nxt = self.camera_:copy()
	if self.mappy_:is_visible() then
		nxt:follow(self.mappy_:wx())
	end
	return nxt:scroll_px()
end

function MansionWorld:follow_mappy()
	self.mappy_:finish_walk_step(self.camera_)
	if self.mappy_:is_visible() then
		self.camera_:follow(self.mappy_:wx())
	else
		self.camera_:forget_target()
	end
end

function MansionWorld:resolve_microwave(mw_res)
	local mw = self.microwave_
	for _, cat in ipairs(self.cats_) do
		if cat:is_active() and not cat:is_swept()
			and mw:hits_cat(cat:wx(), cat:uy(), self.camera_:scroll_px(), cat:is_live_ai()) then
			cat:sweep_by_microwave(mw:dir())
		end
	end
	if mw_res.beam_finished then
		push(self.pending_sfx_, "stop:sfx_microwave")
		local swept_count = 0
		local goro_swept = false
		local slot_idx = 0
		for _, cat in ipairs(self.cats_) do
			if cat:is_live_ai() and not cat:is_goro() and cat:is_wave_carried() then
				swept_count = swept_count + 1
				cat:enter_chimney_wait(slot_idx, self.chimney_timer_)
				slot_idx = slot_idx + 1
			end
		end
		for _, cat in ipairs(self.cats_) do
			if cat:is_live_ai() and cat:is_goro() and cat:is_wave_carried() then
				swept_count = swept_count + 1
				goro_swept = true
				cat:enter_chimney_wait(slot_idx, self.chimney_timer_)
				slot_idx = slot_idx + 1
			end
		end
		if swept_count > 0 then
			self.deferred_wave_points_ = self.deferred_wave_points_
				+ mw:start_score_popup(swept_count, goro_swept, self.camera_:scroll_px())
		end
	end
end

function MansionWorld:step_microwave_only(dt_sec)
	if dt_sec <= 0.0 then
		return
	end
	if self.deferred_wave_points_ > 0 then
		self:award_points(self.deferred_wave_points_)
		self.deferred_wave_points_ = 0
	end
	local mw_res = self.microwave_:update(dt_sec, self.camera_:scroll_px())
	local mappy = self.mappy_
	-- The C++ context leaves mappy_catch_wx at its default of 0.
	local ctx = self:make_cat_ctx(dt_sec, mappy:thrown_dir(), mappy:thrown_lead_wx(), 0.0)
	ctx.chimney_timer = self.chimney_timer_
	for _, cat in ipairs(self.cats_) do
		if cat:is_live_ai() and (cat:is_wave_carried() or cat:is_chimney_waiting()) then
			cat:update_live(dt_sec, ctx)
		end
	end
	self.mappy_caught_ = ctx.mappy_caught_out
	self:resolve_microwave(mw_res)
	self.items_:step(dt_sec, mappy:wx(), mappy:uy(), false, self.hud_, self.pending_sfx_)
	self.items_:step_badge_colour(dt_sec, self.camera_)
	for _, tr in ipairs(self.trampolines_) do
		tr:apply_pending_claim()
		if self.trampoline_task_on_ and tr:task_step() then
			push(self.pending_sfx_, "sfx_trampoline")
		end
	end
end

function MansionWorld:drain_sfx(out)
	event_queue.drain(self.pending_sfx_, out)
end

function MansionWorld:drain_rumble(out)
	self.mappy_:drain_rumble(out)
end

return MansionWorld
