-- Shared mansion simulation. Door and cat methods use zero-based indices.

local event_queue = require "mappy.core.event_queue"
local constants = require "mappy.core.constants"
local hud_mod = require "mappy.core.hud"
local draw = require "mappy.world.mansion_draw"
local mansion_layout = require "mappy.world.mansion_layout"
local MansionStructure = require "mappy.world.mansion_structure"
local round_difficulty = require "mappy.world.round_difficulty"
local Camera = require "mappy.world.camera"
local door_mod = require "mappy.world.door"
local trampoline_mod = require "mappy.world.trampoline"
local Bell = require "mappy.world.bell"
local TrapFloor = require "mappy.world.trap_floor"
local MicrowaveBeam = require "mappy.world.microwave"
local ItemSystem = require "mappy.world.item_system"
local MappyActor = require "mappy.world.mappy_actor"
local CatActor = require "mappy.world.cat_actor"
local GosenzoActor = require "mappy.world.gosenzo_actor"

local kSimStepSec = constants.kSimStepSec
local floor, abs, min = math.floor, math.abs, math.min
local Door, DoorTimer, ChimneyTimer = door_mod.Door, door_mod.DoorTimer, door_mod.ChimneyTimer
local Trampoline = trampoline_mod.Trampoline

local kDoorKnockPoints = 50
local kGoroSurprisePoints = 1000
local kGoroBellPoints = 1000
local kMeowkyBellPoints = 300
local kStunSignSteps = 30
local kStunSignOffset = 16.0
local kStunSignSideWx = 129.0
local kTrampolineLandPoints = 10
local kTrapDropPx = 32.0

local function foot_column(x, dir, right_foot, left_foot)
	return floor((x + (dir > 0 and right_foot or left_foot)) / 8.0)
end
local kMappyFootRight, kMappyFootLeft = 4.0, 13.0
local kCatFootRight, kCatFootLeft = 2.0, 11.0
local kCoinFootRight, kCoinFootLeft = 3.0, 12.0

local function push(list, v)
	list[#list + 1] = v
end

local MansionWorld = {}
MansionWorld.__index = MansionWorld
MansionWorld.emit_draw = draw.emit_draw
MansionWorld.emit_cats = draw.emit_cats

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
		trampolines_ = {},
		bells_ = {},
		stun_signs_ = {},
		bell_step_sec_ = 0.0,
		trap_floors_ = {},
		trap_step_sec_ = 0.0,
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
	self.doors_ = {}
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

	for _, d in ipairs(l.doors) do
		push(self.doors_, Door.new(d.wx, d.uy, d.is_power, d.opens_right, self.door_timer_))
	end
	for _, s in ipairs(l.shafts) do
		push(self.trampolines_, Trampoline.new(s.tramp_wx, s.tramp_uy, s.tramp_w))
	end
	self.items_:load(l.items)
	self.bells_ = {}
	for _, b in ipairs(l.bells) do
		push(self.bells_, Bell.new(b))
	end
	self.stun_signs_ = {}
	self.bell_step_sec_ = 0.0
	self.trap_floors_ = {}
	for _, d in ipairs(l.trap_floors) do
		push(self.trap_floors_, TrapFloor.new(d))
	end
	self.trap_step_sec_ = 0.0
end

function MansionWorld:reset_for_respawn()
	local l = self.layout_
	self.camera_:reset(l.max_scroll_px)
	self.pending_cat_knock_bonus_ = 0
	self.mappy_:reset()
	self.cats_ = {}
	self.gosenzo_:reset()
	local power_spent = {}
	for i, door in ipairs(self.doors_) do
		power_spent[i] = door:power_spent()
	end
	self.doors_ = {}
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

	for i, d in ipairs(l.doors) do
		if d.is_power and i <= #power_spent and power_spent[i] then
			mansion_layout.spend_power_door(l, d)
		end
		push(self.doors_, Door.new(d.wx, d.uy, d.is_power, d.opens_right, self.door_timer_))
	end
	for _, s in ipairs(l.shafts) do
		push(self.trampolines_, Trampoline.new(s.tramp_wx, s.tramp_uy, s.tramp_w))
	end
	for _, tf in ipairs(self.trap_floors_) do
		tf:redraw()
	end
	self.stun_signs_ = {}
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

function MansionWorld:open_door(door_index)
	if door_index >= #self.doors_ then
		return
	end
	local door = self.doors_[door_index + 1]
	if not door:open() then
		return
	end
	door:set_mappy_request()
	if not door:is_power() then
		local swing_dir = door:opens_right() and 1 or -1
		self:knock_cats_at_door(door, swing_dir)
	end
end

function MansionWorld:press_door(door_index)
	if door_index >= #self.doors_ then
		return
	end
	for _, other in ipairs(self.doors_) do
		other:set_last_mappy_press(false)
	end
	local door = self.doors_[door_index + 1]
	door:set_last_mappy_press(true)
	if door:is_closed() then
		self:open_door(door_index)
		if door:mappy_request_pending() then
			door:take_last_beat()
		end
	elseif door:is_open() and door:close() then
		door:set_mappy_request()
		door:take_last_beat()
		local knocked = 0
		for _, cat in ipairs(self.cats_) do
			local k = cat:knock_by_shut_press(door)
			if k == 1 then
				knocked = knocked + 1
			elseif k == 2 then
				self.pending_cat_knock_bonus_ = self.pending_cat_knock_bonus_ + 1
			end
		end
		self:add_door_knock_bonus(knocked)
	end
end

-- Returns the 0-based door index, or #doors for none.
function MansionWorld:door_for_press(pressed_facing_right)
	local edge = self.camera_:scroll_px() - 1.0
	local left_col = floor(edge / 8.0 + 1e-6) * 8.0
	local right_col = floor((edge + 223.0) / 8.0 + 1e-6) * 8.0 - 8.0
	local n = #self.doors_
	local best_idx = n
	local best_hinge = 0.0
	local mappy = self.mappy_
	for i = 0, n - 1 do
		local d = self.doors_[i + 1]
		if not (abs(d:floor_uy() - mappy:uy()) >= 6.0) then
			local h_wx = d:hinge_wx()
			local off_screen
			if pressed_facing_right then
				off_screen = h_wx > right_col + 1e-6
			else
				off_screen = h_wx < left_col - 1e-6
			end
			if not off_screen then
				if not pressed_facing_right then
					if h_wx <= mappy:wx() + 4.0 and (best_idx == n or h_wx > best_hinge) then
						best_idx = i
						best_hinge = h_wx
					end
				elseif h_wx >= mappy:wx() + 10.0 and (best_idx == n or h_wx < best_hinge) then
					best_idx = i
					best_hinge = h_wx
				end
			end
		end
	end
	return best_idx
end

function MansionWorld:knock_cats_at_door(door, swing_dir)
	local knocked = 0
	for _, cat in ipairs(self.cats_) do
		if cat:is_active() and not cat:is_swept() then
			local same_floor = abs(cat:uy() - (door:uy() + 8.0)) < 6.0
			if not (cat:is_live_ai() and cat:is_walking() and cat:move_dir() == -swing_dir) then
				local in_swing
				if swing_dir > 0 then
					in_swing = cat:wx() >= door:wx() - 4.0 and cat:wx() <= door:wx() + 24.0
				else
					in_swing = cat:wx() <= door:wx() + 28.0 and cat:wx() >= door:wx() - 2.0
				end
				if same_floor and in_swing and (cat:is_knockable() or not cat:is_live_ai()) then
					if cat:is_knockable() then
						knocked = knocked + 1
					end
					cat:hit_by_door(swing_dir)
				end
			end
		end
	end
	self:add_door_knock_bonus(knocked)
end

function MansionWorld:add_door_knock_bonus(cats)
	if cats > 0 then
		self:award_points(kDoorKnockPoints * cats)
	end
end

function MansionWorld:award_points(points)
	if hud_mod.add_score(self.hud_, points) then
		push(self.pending_sfx_, "sfx_extra_life")
	end
end

local function stun_sign_for(cat, goro)
	local cat_px_x = floor(cat:wx() + 1e-6)
	return {
		goro = goro,
		wx = cat_px_x + ((cat_px_x <= kStunSignSideWx) and kStunSignOffset or -kStunSignOffset),
		uy = floor(cat:uy() + 1e-6),
		age_steps = 0,
	}
end

function MansionWorld:step_bells(dt_sec, swing_only)
	self.bell_step_sec_ = self.bell_step_sec_ + dt_sec
	while self.bell_step_sec_ + 1e-9 >= kSimStepSec do
		self.bell_step_sec_ = self.bell_step_sec_ - kSimStepSec
		for _, sign in ipairs(self.stun_signs_) do
			sign.age_steps = sign.age_steps + 1
			if sign.age_steps == 1 and self.hud_.score_enabled then
				self:award_points(sign.goro and kGoroBellPoints or kMeowkyBellPoints)
				push(self.pending_sfx_, "sfx_door")
			end
		end
		local kept = {}
		for _, s in ipairs(self.stun_signs_) do
			if not (s.age_steps > kStunSignSteps) then
				push(kept, s)
			end
		end
		self.stun_signs_ = kept
		for _, bell in ipairs(self.bells_) do
			bell:step(swing_only and -1000.0 or self.mappy_:wx(), swing_only and 1000.0 or self.mappy_:uy())
			if not (swing_only or bell:state() ~= "falling") then
				for pass = 0, 1 do
					for _, cat in ipairs(self.cats_) do
						if not (cat:is_goro() ~= (pass == 0) or not bell:hits(cat:wx(), cat:uy()) or not cat:hit_by_bell()) then
							push(self.stun_signs_, stun_sign_for(cat, cat:is_goro()))
						end
					end
				end
			end
		end
	end
end

function MansionWorld:trap_hole_at(foot_col, floor_uy)
	for _, tf in ipairs(self.trap_floors_) do
		if tf:is_hole_at(foot_col, floor_uy) then
			return tf
		end
	end
	return nil
end

function MansionWorld:check_mappy_on_trap_floors()
	local mappy = self.mappy_
	if #self.trap_floors_ == 0 or mappy:walk_dir() == 0 then
		return
	end
	local col = foot_column(mappy:wx(), mappy:walk_dir(), kMappyFootRight, kMappyFootLeft)
	local hole = self:trap_hole_at(col, mappy:uy())
	if hole then
		mappy:begin_trap_fall(min(self.layout_.bottom_floor_uy, hole:floor_uy() + kTrapDropPx))
		return
	end
	for _, tf in ipairs(self.trap_floors_) do
		local b = tf:panel_mask(col, mappy:uy())
		if b ~= 0 then
			tf:add_mark(b)
			return
		end
	end
	local tfs = self.trap_floors_
	if tfs[1]:marks() == 3 then
		tfs[1]:open()
	elseif #tfs > 1 and tfs[2]:marks() == 3 then
		tfs[2]:open()
	elseif #tfs > 1 then
		tfs[2]:clear_marks()
	end
end

function MansionWorld:check_walkers_on_trap_floors()
	if #self.trap_floors_ == 0 then
		return
	end
	local bottom = self.layout_.bottom_floor_uy
	for _, cat in ipairs(self.cats_) do
		if cat:is_walking() then
			local col = foot_column(cat:wx(), cat:move_dir(), kCatFootRight, kCatFootLeft)
			local hole = self:trap_hole_at(col, cat:uy())
			if hole then
				cat:begin_trap_fall(min(bottom, hole:floor_uy() + kTrapDropPx))
			end
		end
		if cat:take_trap_landing() then
			push(self.stun_signs_, stun_sign_for(cat, false))
		end
	end
	local g = self.gosenzo_
	if g:is_walking() then
		local col = foot_column(g:wx(), g:move_dir(), kCoinFootRight, kCoinFootLeft)
		local hole = self:trap_hole_at(col, g:uy())
		if hole then
			g:begin_trap_fall(min(bottom, hole:floor_uy() + kTrapDropPx))
		end
	end
end

function MansionWorld:step_trap_floor_timers(dt_sec)
	if #self.trap_floors_ == 0 then
		return
	end
	self.trap_step_sec_ = self.trap_step_sec_ + dt_sec
	while self.trap_step_sec_ + 1e-9 >= kSimStepSec do
		self.trap_step_sec_ = self.trap_step_sec_ - kSimStepSec
		for _, tf in ipairs(self.trap_floors_) do
			tf:step()
		end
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
		for _, tf in ipairs(self.trap_floors_) do
			tf:step()
		end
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

	local function step_door_flash()
		if not self.mappy_caught_ and not mappy:fell_through() then
			for _, door in ipairs(self.doors_) do
				door:update_flash(dt_sec)
			end
		end
	end

	if self.frozen_ and self.mappy_moves_while_frozen_ and not self.mappy_caught_ then
		self.mappy_moves_while_frozen_ = false
		mappy:update(dt_sec, input, self.layout_, self.doors_, self.trampolines_, self.pending_sfx_)
	end
	if self.frozen_ or halted then
		step_door_flash()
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
	local pressed_thrown_dir = 0
	local pressed_thrown_wx = mappy:wx()
	if input.action_door and mappy:is_visible() and mappy:is_on_floor() and mappy:thrown_dir() == 0 then
		local idx = self:door_for_press(pressed_facing_right)
		if idx < #self.doors_ then
			local doors_after = {}
			for i, d in ipairs(self.doors_) do
				doors_after[i] = d:copy()
			end
			local door = doors_after[idx + 1]
			if door:is_closed() then
				if door:open() then
					door:set_mappy_request()
					if door:mappy_request_pending() then
						door:take_last_beat()
					end
				end
			elseif door:is_open() and door:close() then
				door:set_mappy_request()
				door:take_last_beat()
			end
			local mappy_after = mappy:copy()
			mappy_after:knock_after_door_press(doors_after)
			pressed_thrown_dir = mappy_after:thrown_dir()
			pressed_thrown_wx = mappy_after:wx()
		end
	end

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
	step_door_flash()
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
		pressed_thrown_dir ~= 0 and pressed_thrown_wx or mappy:thrown_lead_wx(),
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

	if input.action_door and mappy:is_visible() and mappy:is_on_floor() then
		local best_idx = self:door_for_press(pressed_facing_right)
		if best_idx < #self.doors_ then
			self:press_door(best_idx)
			mappy:knock_after_door_press(self.doors_)
		end
	end

	for _, door in ipairs(self.doors_) do
		local ev = door:update(dt_sec)
		if ev.fire_microwave then
			local wave_dir = door:opens_right() and 1 or -1
			local wave_wx = door:opens_right() and (door:wx() + 1.0) or door:wx()
			self.microwave_:fire(wave_wx, door:uy() - 8.0, wave_dir)
		end
		if ev.microwave_sfx then
			push(self.pending_sfx_, "sfx_microwave")
		end
	end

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
