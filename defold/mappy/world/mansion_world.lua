-- Shared mansion simulation. Door and cat methods use zero-based indices.

local event_queue = require "mappy.core.event_queue"
local hud_mod = require "mappy.core.hud"
local draw = require "mappy.world.mansion_draw"
local doors = require "mappy.world.mansion_doors"
local hazards = require "mappy.world.mansion_hazards"
local wave = require "mappy.world.mansion_wave"
local cats = require "mappy.world.mansion_cats"
local burst = require "mappy.world.burst"
local adrenaline = require "mappy.world.adrenaline"
local clover = require "mappy.world.clover"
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

local DoorTimer, ChimneyTimer = door_mod.DoorTimer, door_mod.ChimneyTimer
local Trampoline = trampoline_mod.Trampoline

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
MansionWorld.microwave_busy = wave.microwave_busy
MansionWorld.resolve_microwave = wave.resolve_microwave
MansionWorld.make_cat_ctx = cats.make_cat_ctx
MansionWorld.step_game_over = cats.step_game_over

-- The skills that can undo a settled catch, in the order the owner chose.
function MansionWorld:try_skills()
	return adrenaline.try(self) or burst.try(self)
end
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
		cat_ctx_ = {},
		gosenzo_ = GosenzoActor.new(),
		door_timer_ = DoorTimer.new(),
		chimney_timer_ = ChimneyTimer.new(),
		doors_ = {},
		door_events_ = {},
		trampolines_ = {},
		microwave_ = MicrowaveBeam.new(),
		wave_events_ = {},
		items_ = ItemSystem.new(),
		hud_ = hud_mod.hud_state(),
		side_choices_ = side_choices,
		mappy_caught_ = false,
		caught_by_cat_ = false,
		touch_sides_ = {}, touch_hunting_ = {},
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
	self.cat_ctx_ = {}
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
	self.skills_ = nil
	self:end_skills()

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
	self.cat_ctx_ = {}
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
	self:end_skills()
	if self.skills_ then self.skills_:refill() end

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
-- Only the game with the round map has skills (mappy/world/skills.lua).
function MansionWorld:set_skills(skills) self.skills_ = skills end
function MansionWorld:skills() return self.skills_ end
function MansionWorld:end_skills()
	self.burst_, self.clover_ = nil, nil
	adrenaline.stop(self)
end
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

function MansionWorld:step(dt_sec, input)
	if dt_sec <= 0.0 then
		return
	end
	wave.pay_pending(self)
	for _, tr in ipairs(self.trampolines_) do
		tr:apply_pending_claim()
	end

	local in_catch_grace = cats.take_grace_step(self)
	local halted = self.mappy_caught_ and not in_catch_grace
	local mappy = self.mappy_
	if self.run_ and not halted then input = adrenaline.steer(self, input) end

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
	local floor_start_wx = mappy:is_on_floor() and mappy:wx() or nil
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

	if in_catch_grace then cats.recheck_catch(self, pressed_thrown_dir) end
	local cats_parked = self.mappy_caught_ and in_catch_grace and self:microwave_busy()
	doors.step_flash(self, dt_sec)
	local fell_out = mappy:fell_through()
	local mw_res = wave.advance(self, dt_sec)

	local ctx = cats.prepare_step(self, dt_sec, pressed_thrown_dir, floor_start_wx)
	self:step_bells(dt_sec, false)
	cats.step(self, dt_sec, ctx, cats_parked)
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
	if self.skills_ then
		self.skills_:step(dt_sec)
		burst.step(self, dt_sec)
		adrenaline.step(self, dt_sec)
		clover.step(self, dt_sec)
	end

	self.items_:step(dt_sec, mappy:wx(), mappy:uy(), mappy:is_on_floor(), self.hud_, self.pending_sfx_)
	self.items_:step_badge_colour(dt_sec, self.camera_)
	self:follow_mappy()
	if fell_out then
		self.mappy_caught_ = true
	end
end

function MansionWorld:scroll_after_mappy_px()
	if not self.mappy_:is_visible() then return self.camera_:scroll_px() end
	return self.camera_:scroll_if_following(self.mappy_:wx())
end

function MansionWorld:follow_mappy()
	self.mappy_:finish_walk_step(self.camera_)
	if self.mappy_:is_visible() then
		self.camera_:follow(self.mappy_:wx())
	else
		self.camera_:forget_target()
	end
end

function MansionWorld:step_microwave_only(dt_sec)
	if dt_sec <= 0.0 then
		return
	end
	wave.step_only(self, dt_sec)
	self:step_item_popups_only(dt_sec)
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
