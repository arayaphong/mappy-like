-- Runs N fixed steps with no window and writes the state and intent traces.
--
-- Every trace line is written field by field in the C++ order and number format (json_out), so
-- tools/intent-check.py and tools/transition-matrix.py read the same text from both programs.
-- Not ported: --dump-frames (pictures are checked with still captures) and --record-input.

local constants = require "mappy.core.constants"
local dc = require "mappy.core.draw_commands"
local numeric = require "mappy.support.numeric"
local J = require "mappy.support.json_out"
local InputScript = require "mappy.app.input_script"
local GameSession = require "mappy.app.game_session"
local MapSession = require "mappy.app.map_session"
local cat_side_script = require "mappy.world.cat_side_script"
local fixtures = require "test.fixtures"
local ce = require "mappy.core.control_events"

local colors = constants.colors
local kRefW, kRefH = constants.kRefW, constants.kRefH
local kSimStepSec = constants.kSimStepSec
local trunc = numeric.trunc
local num, int, bool, str = J.num, J.int, J.bool, J.str
local concat = table.concat

local M = {}

---------------------------------------------------------------------------------------------------
-- Test pokes (MAPPY_TEST_POKE="STEP:who=A,B,C;...") are applied before the matching step.

-- sscanf conversions: each returns the value and the position after it, or nil.
local function scan_uint(s, pos)
	local a, b, digits = s:find("^%s*%+?(%d+)", pos)
	if not a then
		return nil
	end
	return tonumber(digits), b + 1
end

local function scan_int(s, pos)
	local a, b, digits = s:find("^%s*([+-]?%d+)", pos)
	if not a then
		return nil
	end
	return tonumber(digits), b + 1
end

local function scan_double(s, pos)
	local a, b, mant = s:find("^%s*([+-]?%d*%.?%d*)", pos)
	if not a or not mant:find("%d") then
		return nil
	end
	local e1, e2, expo = s:find("^([eE][+-]?%d+)", b + 1)
	if e1 then
		mant = mant .. expo
		b = e2
	end
	return tonumber(mant), b + 1
end

local function scan_lit(s, pos, lit)
	if s:sub(pos, pos + #lit - 1) == lit then
		return pos + #lit
	end
	return nil
end

-- "%llu:%15[a-z0-9]=%lf,%lf,%d"; nil unless all five convert.
local function scan_poke(item)
	local step, pos = scan_uint(item, 1)
	if not step then return nil end
	pos = scan_lit(item, pos, ":")
	if not pos then return nil end
	local a, b = item:find("^[a-z0-9]+", pos)
	if not a then return nil end
	local who = item:sub(a, b)
	if #who > 15 then
		-- %15[...] stops after 15 characters and the '=' that follows does not match.
		return nil
	end
	pos = scan_lit(item, b + 1, "=")
	if not pos then return nil end
	local wx, uy, dir
	wx, pos = scan_double(item, pos)
	if not wx then return nil end
	pos = scan_lit(item, pos, ",")
	if not pos then return nil end
	uy, pos = scan_double(item, pos)
	if not uy then return nil end
	pos = scan_lit(item, pos, ",")
	if not pos then return nil end
	dir, pos = scan_int(item, pos)
	if not dir then return nil end
	return step, who, wx, uy, dir
end

-- std::atoi of the characters after a prefix.
local function atoi(s)
	local n = s:match("^%s*([+-]?%d+)")
	return n and tonumber(n) or 0
end

local POKE_KINDS = {
	goro = -2, reds = -3, hud = -4, hudpoke = -14, clear = -7, pops = -9, top5 = -10,
	hurry = -8, bonuslife = -12, course = -11, tramp = -15, fall = -16, stand = -17,
	gos = -19, trapopen = -20, top5start = -21, caught = -22, leap = -23, bonusrise = -24,
}

function M.parse_test_pokes(spec)
	local out = {}
	if spec == nil then
		return out
	end
	local pos = 1
	while pos <= #spec do
		local stop = spec:find(";", pos, true) or (#spec + 1)
		local item = spec:sub(pos, stop - 1)
		pos = stop + 1
		local step, who, wx, uy, dir = scan_poke(item)
		if step then
			local cat = -1 -- Mappy, also for an unknown name (as in the C++)
			if who:sub(1, 7) == "catfall" then
				cat = -100 - atoi(who:sub(8))
			elseif who:sub(1, 3) == "cat" then
				cat = atoi(who:sub(4))
			elseif POKE_KINDS[who] then
				cat = POKE_KINDS[who]
			end
			out[#out + 1] = { step = step, cat = cat, wx = wx, uy = uy, dir = dir }
		end
	end
	return out
end

local function apply_test_poke(session, p)
	local ps = session:play_scene()
	if p.cat == -2 then
		fixtures.pop_goro_balloon(ps:bonus_scene())
	elseif p.cat == -3 then
		fixtures.pop_red_balloons(ps:bonus_scene(), trunc(p.wx), p.dir > 0)
	elseif p.cat == -9 then
		fixtures.set_pop_count(ps:bonus_scene(), trunc(p.wx), p.uy > 0.5)
	elseif p.cat == -12 then
		ps:world():hud().bonus_lives_given = trunc(p.wx)
	elseif p.cat == -11 then
		fixtures.set_course_round(ps:bonus_scene(), trunc(p.wx))
	elseif p.cat == -21 then
		-- Isolate score-table fixtures from the duration of the live demo.
		session:seek_scene("top5")
	elseif p.cat == -10 then
		fixtures.set_top5_row(session, p.dir, trunc(p.wx), trunc(p.uy))
	elseif p.cat == -15 then
		local list = ps:world():trampolines()
		local index = trunc(p.wx)
		if index >= 0 and index < #list then
			local trampoline = list[index + 1]
			trampoline:reset_bounce()
			for _ = 1, trunc(p.uy) do
				trampoline:increment_bounce()
			end
			if p.dir > 0 then
				trampoline:claim(p.dir == 1)
			end
		end
	elseif p.cat == -16 then
		fixtures.mappy_start_shaft_fall(ps:world():mappy(), p.dir, p.wx, p.uy)
	elseif p.cat == -17 then
		fixtures.mappy_place_on_floor(ps:world():mappy(), p.wx, p.uy, p.dir > 0)
	elseif p.cat <= -100 then
		local cats = ps:world():cats()
		local index = -p.cat - 100
		if index >= 0 and index < #cats then
			fixtures.cat_start_shaft_fall(cats[index + 1], p.dir, p.wx, p.uy)
		end
	elseif p.cat == -19 then
		fixtures.gosenzo_place_walking(ps:world():gosenzo(), p.wx, p.uy, p.dir)
	elseif p.cat == -20 then
		local floors = ps:world():trap_floors()
		local index = trunc(p.wx)
		if index >= 0 and index < #floors then
			floors[index + 1]:open()
		end
	elseif p.cat == -24 then
		fixtures.bonus_rise(ps:bonus_scene(), p.wx, p.uy)
	elseif p.cat == -23 then
		-- Shaft and floor, then the side with who leaps: 1 for Mappy, 2 for the first cat and so on.
		local world, side, who = ps:world(), p.dir > 0 and 1 or -1, math.abs(p.dir)
		local shaft = trunc(p.wx)
		if who == 1 then
			fixtures.mappy_leave_shaft(world:mappy(), world:layout(), shaft, p.uy, side)
		elseif world:cats()[who - 1] then
			fixtures.cat_leave_shaft(world:cats()[who - 1], world:layout(), shaft, p.uy, side)
		end
	elseif p.cat == -22 then
		ps:begin_caught()
	elseif p.cat == -7 then
		fixtures.force_clear(ps, trunc(p.wx))
	elseif p.cat == -8 then
		fixtures.set_hurry_steps(ps, trunc(p.wx), trunc(p.uy))
	elseif p.cat == -4 or p.cat == -14 then
		local hud = ps:world():hud()
		hud.score_1up = trunc(p.wx)
		hud.reserve_lives = trunc(p.uy)
		if p.dir > 0 then
			hud.high_score = p.dir
		end
	else
		local world = ps:world()
		if p.cat < 0 then
			world:mappy():set_position(p.wx, p.uy)
			world:mappy():set_facing_right(p.dir > 0)
		elseif p.cat < #world:cats() then
			fixtures.cat_place_walking(world:cats()[p.cat + 1], p.wx, p.uy, p.dir)
		end
	end
end

-- A clear poke acts before the step's picture is taken; the others just before the step itself.
local function apply_test_pokes(session, pokes, step, before_picture)
	for _, p in ipairs(pokes) do
		if p.step == step and (p.cat == -7) == before_picture then
			apply_test_poke(session, p)
		end
	end
end

---------------------------------------------------------------------------------------------------
-- StateSnapshot

local function new_snapshot()
	return {
		top5 = {},
		mode = "",
		scene_phase = "",
		bonus_phase = "",
		in_play = false,
		round = 0,
		score = 0,
		high_score = 0,
		lives = 0,
		hurry_stage = 0,
		caught = false,
		scroll_px = 0.0,
		items_remaining = 0,
		item_pairs = 0,
		item_blink_pair = -1,
		item_badge_showing = false,
		items = {},
		mappy_state = "",
		mappy_x = 0.0,
		mappy_y = 0.0,
		mappy_facing_right = true,
		mappy_shaft = 0,
		mappy_aim_dir = 0,
		cats = {},
		gosenzo_active = false,
		gosenzo_state = "inactive",
		gosenzo_x = 0.0,
		gosenzo_y = 0.0,
		microwave_active = false,
		microwave_score = false,
		microwave_x = 0.0,
		microwave_dir = 0,
		trampolines = {},
		bells = {},
		trap_floors = {},
		doors = {},
	}
end

local function append_cats(snap, world)
	for _, cat in ipairs(world:cats()) do
		snap.cats[#snap.cats + 1] = {
			kind = cat:kind_name(),
			state = cat:state_name(),
			x = cat:wx(),
			y = cat:uy(),
			active = cat:is_active(),
			swept = cat:is_swept(),
			hiding = cat:is_hiding(),
			surprised = cat:is_surprised(),
			dir = cat:move_dir(),
		}
	end
end

local function append_trampolines(snap, list)
	for _, tr in ipairs(list) do
		snap.trampolines[#snap.trampolines + 1] = {
			x = tr:wx(), bounces = tr:bounce_count(), broken = tr:is_broken(), frame = tr:frame(), bouncer = tr:bouncer(),
		}
	end
end

local function set_mappy(snap, m, with_aim)
	snap.mappy_state = m:state_name()
	snap.mappy_x = m:wx()
	snap.mappy_y = m:uy()
	snap.mappy_facing_right = m:facing_right()
	snap.mappy_shaft = m:shaft_idx()
	if with_aim then
		snap.mappy_aim_dir = m:rise_aim_dir()
	end
end

function M.capture_snapshot(session)
	local snap = new_snapshot()
	snap.mode = session:mode_name()
	for _, e in ipairs(session:top5()) do
		snap.top5[#snap.top5 + 1] = int(e.score) .. " " .. int(e.round) .. " " .. e.name
	end
	snap.high_score = session:high_score()

	if not session:in_play_mode() then
		local demo = session:demo_scene()
		if demo then
			local world = demo:world()
			snap.scene_phase = "demo"
			snap.demo_phase = demo:phase_name()
			snap.demo_decision = demo:demo_decision()
			snap.round = world:hud().round_number
			snap.hurry_stage = demo:hurry_stage()
			snap.items_remaining = world:items():remaining_count()
			snap.scroll_px = world:camera():scroll_px()
			snap.caught = world:is_mappy_caught()
			set_mappy(snap, world:mappy(), true)
			append_cats(snap, world)
		end
		return snap
	end

	snap.in_play = true
	local ps = session:play_scene()
	snap.scene_phase = ps:phase_name()

	if ps:in_bonus_round() then
		local bs = ps:bonus_scene()
		snap.bonus_phase = bs:phase_name()
		snap.round = bs:round_number()
		snap.score = bs:score_1up()
		snap.high_score = bs:high_score()
		snap.lives = bs:reserve_lives()
		snap.scroll_px = bs:camera_scroll_px()
		snap.items_remaining = bs:balloons_remaining()
		snap.mappy_state = bs:mappy_state_name()
		snap.mappy_x = bs:mappy_wx()
		snap.mappy_y = bs:mappy_uy()
		snap.mappy_facing_right = bs:mappy_facing_right()
		snap.mappy_shaft = bs:shaft_idx()
		append_trampolines(snap, bs:trampolines())
		return snap
	end

	local world = ps:world()
	local hud = world:hud()
	snap.round = hud.round_number
	snap.score = hud.score_1up
	snap.high_score = hud.high_score
	snap.lives = hud.reserve_lives
	snap.hurry_stage = ps:hurry_stage()
	snap.caught = world:is_mappy_caught()
	snap.scroll_px = world:camera():scroll_px()
	local items = world:items()
	snap.items_remaining = items:remaining_count()
	snap.item_pairs = items:completed_pairs()
	snap.item_blink_pair = items:active_blink_pair()
	snap.item_badge_showing = items:any_badge_showing()
	for _, inst in ipairs(items:items()) do
		snap.items[#snap.items + 1] = { x = inst.def.wx, y = inst.def.uy, pair_id = inst.def.pair_id, collected = inst.collected }
	end

	set_mappy(snap, world:mappy(), true)
	append_cats(snap, world)

	local gz = world:gosenzo()
	snap.gosenzo_active = gz:is_active()
	snap.gosenzo_state = gz:state_name()
	snap.gosenzo_x = gz:wx()
	snap.gosenzo_y = gz:uy()
	local mw = world:microwave()
	snap.microwave_active = mw:is_active()
	snap.microwave_score = mw:is_score_active()
	snap.microwave_x = mw:wx()
	snap.microwave_dir = mw:dir()

	append_trampolines(snap, world:trampolines())
	for _, bell in ipairs(world:bells()) do
		snap.bells[#snap.bells + 1] = { state = bell:state_name(), x = bell:wx(), y = bell:uy() }
	end
	for _, tf in ipairs(world:trap_floors()) do
		snap.trap_floors[#snap.trap_floors + 1] = {
			state = tf:state_name(), column = tf:column(), y = tf:floor_uy(), marks = tf:marks(), open_steps = tf:open_steps(),
		}
	end
	for _, door in ipairs(world:doors()) do
		snap.doors[#snap.doors + 1] = {
			x = door:wx(),
			y = door:uy(),
			power = door:is_power(),
			power_spent = door:power_spent(),
			opens_right = door:opens_right(),
			mappy_req = door:mappy_request_pending(),
			closed = door:is_closed(),
			opening = door:is_opening(),
			open = door:is_open(),
			closing = door:is_closing(),
		}
	end
	return snap
end

---------------------------------------------------------------------------------------------------
-- JSON writers. `b` is a buffer (Lua array of strings) the caller concatenates.

local function put(b, s)
	b[#b + 1] = s
end

local function write_mappy_and_cats(b, snap)
	put(b, ',"mappy":{"state":' .. str(snap.mappy_state))
	put(b, ',"x":' .. num(snap.mappy_x))
	put(b, ',"y":' .. num(snap.mappy_y))
	put(b, ',"facing_right":' .. bool(snap.mappy_facing_right) .. ',"shaft":' .. int(snap.mappy_shaft) ..
		',"aim_dir":' .. int(snap.mappy_aim_dir) .. "}")
	put(b, ',"cats":[')
	for i, c in ipairs(snap.cats) do
		if i > 1 then put(b, ",") end
		put(b, '{"kind":' .. str(c.kind) .. ',"state":' .. str(c.state) .. ',"x":' .. num(c.x) .. ',"y":' .. num(c.y) ..
			',"active":' .. bool(c.active) .. ',"swept":' .. bool(c.swept) .. ',"hiding":' .. bool(c.hiding) ..
			',"surprised":' .. bool(c.surprised) .. ',"dir":' .. int(c.dir) .. "}")
	end
	put(b, "]")
end

local function write_state_fields(b, snap)
	put(b, '"mode":' .. str(snap.mode))
	put(b, ',"scene_phase":' .. str(snap.scene_phase))
	if snap.bonus_phase ~= "" then
		put(b, ',"bonus_phase":' .. str(snap.bonus_phase))
	end

	if snap.in_play then
		put(b, ',"round":' .. int(snap.round) .. ',"score":' .. int(snap.score) .. ',"high_score":' .. int(snap.high_score) ..
			',"lives":' .. int(snap.lives) .. ',"hurry_stage":' .. int(snap.hurry_stage) .. ',"caught":' .. bool(snap.caught) ..
			',"scroll_px":' .. num(snap.scroll_px))
		put(b, ',"items_remaining":' .. int(snap.items_remaining) .. ',"item_pairs":' .. int(snap.item_pairs) ..
			',"item_blink_pair":' .. int(snap.item_blink_pair) .. ',"item_badge_showing":' .. bool(snap.item_badge_showing) ..
			',"items":[')
		for i, it in ipairs(snap.items) do
			if i > 1 then put(b, ",") end
			put(b, '{"x":' .. num(it.x) .. ',"y":' .. num(it.y) .. ',"pair":' .. int(it.pair_id) ..
				',"collected":' .. bool(it.collected) .. "}")
		end
		put(b, "]")

		write_mappy_and_cats(b, snap)

		put(b, ',"gosenzo":{"active":' .. bool(snap.gosenzo_active) .. ',"state":' .. str(snap.gosenzo_state) ..
			',"x":' .. num(snap.gosenzo_x) .. ',"y":' .. num(snap.gosenzo_y) .. "}")
		put(b, ',"microwave":{"active":' .. bool(snap.microwave_active) .. ',"score":' .. bool(snap.microwave_score) ..
			',"x":' .. num(snap.microwave_x) .. ',"dir":' .. int(snap.microwave_dir) .. "}")

		put(b, ',"trampolines":[')
		for i, tr in ipairs(snap.trampolines) do
			if i > 1 then put(b, ",") end
			put(b, '{"x":' .. num(tr.x) .. ',"bounces":' .. int(tr.bounces) .. ',"broken":' .. bool(tr.broken) ..
				',"frame":' .. int(tr.frame) .. ',"bouncer":' .. int(tr.bouncer) .. "}")
		end
		put(b, "]")

		put(b, ',"bells":[')
		for i, bl in ipairs(snap.bells) do
			if i > 1 then put(b, ",") end
			put(b, '{"state":' .. str(bl.state) .. ',"x":' .. num(bl.x) .. ',"y":' .. num(bl.y) .. "}")
		end
		put(b, "]")

		put(b, ',"trap_floors":[')
		for i, tf in ipairs(snap.trap_floors) do
			if i > 1 then put(b, ",") end
			put(b, '{"state":' .. str(tf.state) .. ',"column":' .. int(tf.column) .. ',"y":' .. num(tf.y) ..
				',"marks":' .. int(tf.marks) .. ',"open_steps":' .. int(tf.open_steps) .. "}")
		end
		put(b, "]")

		put(b, ',"doors":[')
		for i, d in ipairs(snap.doors) do
			if i > 1 then put(b, ",") end
			put(b, '{"x":' .. num(d.x) .. ',"y":' .. num(d.y) .. ',"power":' .. bool(d.power) ..
				',"power_spent":' .. bool(d.power_spent) .. ',"opens_right":' .. bool(d.opens_right) ..
				',"mappy_req":' .. bool(d.mappy_req) .. ',"closed":' .. bool(d.closed) .. ',"opening":' .. bool(d.opening) ..
				',"open":' .. bool(d.open) .. ',"closing":' .. bool(d.closing) .. "}")
		end
		put(b, "]")
	else
		if snap.scene_phase == "demo" then
			put(b, ',"round":' .. int(snap.round) .. ',"score":null,"high_score":' .. int(snap.high_score) ..
				',"lives":null,"hurry_stage":' .. int(snap.hurry_stage) .. ',"caught":' .. bool(snap.caught) ..
				',"scroll_px":' .. num(snap.scroll_px) .. ',"items_remaining":' .. int(snap.items_remaining) ..
				',"demo_phase":' .. str(snap.demo_phase) .. ',"demo_decision":' .. str(snap.demo_decision))
			write_mappy_and_cats(b, snap)
		else
			put(b, ',"round":null,"score":null,"high_score":' .. int(snap.high_score) ..
				',"lives":null,"hurry_stage":0,"caught":' .. bool(snap.caught) .. ',"scroll_px":null,"items_remaining":null')
			put(b, ',"mappy":null,"cats":[]')
		end
		put(b, ',"gosenzo":null,"microwave":null,"trampolines":[],"bells":[],"doors":[]')
	end

	put(b, ',"top5":[')
	for i, row in ipairs(snap.top5) do
		if i > 1 then put(b, ",") end
		put(b, str(row))
	end
	put(b, "]")
end

local function write_sfx_array(b, sfx)
	put(b, "[")
	for i, s in ipairs(sfx) do
		if i > 1 then put(b, ",") end
		put(b, str(s))
	end
	put(b, "]")
end

function M.state_line(step, snap, sfx)
	local b = { '{"step":' .. int(step) .. "," }
	write_state_fields(b, snap)
	put(b, ',"sfx":')
	write_sfx_array(b, sfx)
	put(b, "}\n")
	return concat(b)
end

local TEXT_ROLES = {
	{ colors.kGreen, "green" },
	{ colors.kBlue, "blue" },
	{ colors.kYellow, "yellow" },
	{ colors.kRed, "red" },
	{ colors.kIceWhite, "ice_white" },
	{ colors.kCream, "cream" },
	{ colors.kOrange, "orange" },
	{ colors.kPink, "pink" },
	{ colors.kCyan, "cyan" },
	{ dc.rgb(255, 255, 255), "white" },
}

local TRAMPOLINE_ROLES = {
	{ colors.kGreen, "tramp_stage_0" },
	{ colors.kBlue, "tramp_stage_1" },
	{ colors.kYellow, "tramp_stage_2" },
	{ colors.kRed, "tramp_stage_3" },
}

local function color_role(roles, c)
	for _, entry in ipairs(roles) do
		if dc.rgb_equal(c, entry[1]) then
			return entry[2]
		end
	end
	return "custom"
end

local function write_image_cmds(b, cmds)
	put(b, "[")
	for i, cmd in ipairs(cmds) do
		if i > 1 then put(b, ",") end
		put(b, '{"image":' .. str(cmd.image) .. ',"frame":' .. int(cmd.frame_index) .. ',"x":' .. num(cmd.rel_x * kRefW) ..
			',"y":' .. num(cmd.rel_y * kRefH) .. ',"flip_h":' .. bool(cmd.flip_h))
		if cmd.flip_v then
			put(b, ',"flip_v":true')
		end
		if cmd.frame_w > 0 then
			put(b, ',"frame_w":' .. int(cmd.frame_w))
		end
		if cmd.src_y ~= 0 or cmd.src_h ~= 0 then
			put(b, ',"src_y":' .. int(cmd.src_y) .. ',"src_h":' .. int(cmd.src_h))
		end
		if cmd.rel_w > 0.0 or cmd.rel_h > 0.0 then
			put(b, ',"w":' .. num(cmd.rel_w * kRefW) .. ',"h":' .. num(cmd.rel_h * kRefH))
		end
		put(b, "}")
	end
	put(b, "]")
end

local function write_text_cmds(b, cmds)
	put(b, "[")
	for i, cmd in ipairs(cmds) do
		if i > 1 then put(b, ",") end
		put(b, '{"text":' .. str(cmd.text) .. ',"x":' .. num(cmd.rel_x * kRefW) .. ',"y":' .. num(cmd.rel_y * kRefH) ..
			',"color_role":' .. str(color_role(TEXT_ROLES, cmd.color)) .. "}")
	end
	put(b, "]")
end

local function write_draw_list(b, draw)
	put(b, '"bg_images":')
	write_image_cmds(b, draw.bg_images)

	put(b, ',"bg_doors":[')
	for i, d in ipairs(draw.bg_doors) do
		if i > 1 then put(b, ",") end
		put(b, '{"x":' .. num(d.rel_x * kRefW) .. ',"y":' .. num(d.rel_y * kRefH) .. ',"progress":' .. num(d.progress) ..
			',"is_power":' .. bool(d.is_power) .. ',"opens_right":' .. bool(d.opens_right) ..
			',"closed_color_idx":' .. int(d.closed_color_idx) .. ',"leaf_color_idx":' .. int(d.leaf_color_idx) .. "}")
	end
	put(b, "]")

	put(b, ',"bg_trampolines":[')
	for i, tr in ipairs(draw.bg_trampolines) do
		if i > 1 then put(b, ",") end
		put(b, '{"x":' .. num(tr.rel_x * kRefW) .. ',"y":' .. num(tr.rel_y * kRefH) .. ',"w":' .. num(tr.rel_w * kRefW) ..
			',"dip":' .. num(tr.dip) .. ',"torn":' .. bool(tr.torn) ..
			',"color_role":' .. str(color_role(TRAMPOLINE_ROLES, tr.color)) .. "}")
	end
	put(b, "]")

	put(b, ',"bg_texts":')
	write_text_cmds(b, draw.bg_texts)
	put(b, ',"hud_images":')
	write_image_cmds(b, draw.hud_images)
	put(b, ',"sprites":')
	write_image_cmds(b, draw.sprites)
	put(b, ',"fg_images":')
	write_image_cmds(b, draw.fg_images)
	put(b, ',"fg_texts":')
	write_text_cmds(b, draw.fg_texts)
end

function M.intent_line(step, post_snap, draw, sfx)
	local b = { '{"step":' .. int(step) .. ',"state":{' }
	write_state_fields(b, post_snap)
	put(b, '},"draw":{')
	write_draw_list(b, draw)
	put(b, '},"sfx":')
	write_sfx_array(b, sfx)
	put(b, "}\n")
	return concat(b)
end

---------------------------------------------------------------------------------------------------
-- The run.

-- C++ strtoll/strtol over the whole text.
local function whole_int(s)
	if s == nil or not s:match("^[+-]?%d+$") then
		return nil
	end
	return tonumber(s)
end

-- The headless game setup: cat choices, assets, start round and the
-- input script. Also used by the windowed game's still mode (main/game.script). Returns ctx or
-- nil and the error.
-- world_map: "NAME:ROUNDS PASSED:BEST SCORE OF EACH:PERFECT BONUS ROUNDS" or "new", for the game with the round map. Nothing is saved.
function M.map_session(opts, side_choices)
	if not opts.world_map then return nil end
	local name, cleared, score, perfects = opts.world_map:match("^(...):(%d+):(%d+):(%d+)$")
	if not name then return MapSession.new(nil, nil, side_choices) end
	local best, perfect = {}, {}
	for round = 1, tonumber(cleared) do
		best[round] = tonumber(score)
		if round % 4 == 3 and #perfect < tonumber(perfects) then perfect[#perfect + 1] = round end
	end
	return MapSession.new({ version = 1, name = name, cleared = tonumber(cleared), best = best,
		perfect = perfect }, nil, side_choices)
end

function M.open_session(opts, start_round)
	-- The game itself seeds from the clock (main/game.script); a test run is the same every time.
	-- 2: its first picks are those of the baseline runs, so these compare with tests/intent/ whole.
	math.randomseed(2)
	local ok, err = cat_side_script.load(opts.cat_choices)
	if not ok then
		return nil, err
	end
	local sides = opts.cat_choices and cat_side_script
	local session = M.map_session(opts, sides) or GameSession.new(sides)
	ok, err = session:init(opts.assets or "assets", opts.boot_scenes ~= nil, tonumber(opts.demo_seed))
	if not ok then
		return nil, err
	end
	session:set_start_round(start_round or 1)
	local script = InputScript.new()
	ok, err = script:load(opts.input)
	if not ok then
		return nil, err
	end
	return {
		session = session,
		script = script,
		pokes = M.parse_test_pokes(opts.poke),
		substep_test = opts.substeps ~= nil,
	}
end

-- Starts at a scene (--scene) or from the reset, as run_headless does.
function M.start_session(ctx, scene)
	scene = scene or ""
	local ok, err = true, nil
	if scene ~= "" then
		if not ctx.session:seek_scene(scene) then
			ok, err = false, "unknown scene: " .. scene
		end
	else
		ctx.session:reset()
	end
	ctx.script:reset()
	return ok, err
end

-- One step of run_headless: the pokes, the scripted input and the session step.
-- before_step (optional) runs where the state trace takes its snapshot.
function M.advance(ctx, step, before_step)
	local session = ctx.session
	apply_test_pokes(session, ctx.pokes, step, true)
	if before_step then
		before_step()
	end
	apply_test_pokes(session, ctx.pokes, step, false)
	local ev = ctx.script:step_events(step)
	if ctx.substep_test then
		local hold_ev = ce.step_events()
		hold_ev.p1_input.move_x = ev.p1_input.move_x
		session:step(0.37 * kSimStepSec, ev)
		session:step(0.41 * kSimStepSec, hold_ev)
		session:step(0.22 * kSimStepSec, hold_ev)
	else
		session:step(kSimStepSec, ev)
	end
end

-- opts: the run arguments (string values): headless, input, trace_state, trace_intent, scene,
-- round, demo_seed, cat_choices, assets, poke, substeps, boot_scenes. Returns the exit status and, on failure, the error.
function M.run(opts)
	-- Validate command line options.
	local steps = whole_int(opts.headless)
	if steps == nil or steps < 1 then
		return 2, "--headless requires a positive frame count"
	end
	local start_round = 1
	if opts.round ~= nil then
		start_round = whole_int(opts.round)
		if start_round == nil or start_round < 1 or start_round > 99 then
			return 2, "--round requires an integer in 1..99"
		end
	end
	local state_path = opts.trace_state or ""
	local intent_path = opts.trace_intent or ""
	if state_path == "" and intent_path == "" then
		return 2, "--headless requires --dump-frames, --trace-state, or --trace-intent"
	end

	local ctx, err = M.open_session(opts, start_round)
	if not ctx then
		return 2, err
	end
	local session = ctx.session
	local write_state = state_path ~= ""
	local write_intent = intent_path ~= ""
	local state_out, intent_out
	if write_state then
		state_out = io.open(state_path, "w")
		if not state_out then
			return 2, "cannot open state trace output: " .. state_path
		end
	end
	if write_intent then
		intent_out = io.open(intent_path, "w")
		if not intent_out then
			if state_out then state_out:close() end
			return 2, "cannot open intent trace output: " .. intent_path
		end
	end

	local exit_code, message = 0, nil
	local ok
	ok, err = M.start_session(ctx, opts.scene)
	if not ok then
		exit_code, message = 2, err
	end

	if exit_code == 0 then
		local draw_list = dc.frame_draw_list()
		for step = 0, steps - 1 do
			local snap
			M.advance(ctx, step, function()
				if write_state then
					snap = M.capture_snapshot(session)
				end
			end)
			if write_intent then
				dc.clear(draw_list)
				session:collect_draw_commands(draw_list)
			end
			if write_state or write_intent then
				local step_sfx = {}
				session:drain_sfx(step_sfx)
				if write_state then
					state_out:write(M.state_line(step, snap, step_sfx))
				end
				if write_intent then
					intent_out:write(M.intent_line(step, M.capture_snapshot(session), draw_list, step_sfx))
				end
			end
		end
	end

	for _, f in ipairs({ state_out or false, intent_out or false }) do
		if f then
			local fine = f:flush()
			f:close()
			if not fine and exit_code == 0 then
				exit_code, message = 2, "failed writing a trace"
			end
		end
	end
	return exit_code, message
end

return M
