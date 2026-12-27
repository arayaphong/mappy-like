-- Lists in a layout are 1-based Lua arrays; ids and indices stored in them (shaft.id,
-- layout.entry_shaft, item_type, pair_id) stay 0-based as in C++.

local band = bit.band
local rshift = bit.rshift
local abs, min = math.abs, math.min

local M = {}

-- Constructors with the C++ member defaults; positional like the C++ aggregate initializers.
function M.floor_segment(floor_index, uy, x_min, x_max)
	return { floor_index = floor_index or 0, uy = uy or 240.0, x_min = x_min or 29.0, x_max = x_max or 412.0 }
end

function M.shaft_def(id, tramp_wx, tramp_uy, tramp_w, actor_center_wx, has_left_floors, left_ledge_wx,
		has_right_floors, right_ledge_wx, ceiling_bounce_uy, bottom_floor_uy, top_floor_uy)
	return {
		id = id or 0,
		tramp_wx = tramp_wx or 6.0,
		tramp_uy = tramp_uy or 261.0,
		tramp_w = tramp_w or 28.0,
		actor_center_wx = actor_center_wx or 13.0,
		has_left_floors = has_left_floors or false,
		left_ledge_wx = left_ledge_wx or 0.0,
		has_right_floors = has_right_floors or false,
		right_ledge_wx = right_ledge_wx or 0.0,
		ceiling_bounce_uy = ceiling_bounce_uy or 76.0,
		bottom_floor_uy = bottom_floor_uy or 240.0,
		top_floor_uy = top_floor_uy or 80.0,
	}
end

function M.copy_shaft(s)
	return M.shaft_def(s.id, s.tramp_wx, s.tramp_uy, s.tramp_w, s.actor_center_wx, s.has_left_floors,
		s.left_ledge_wx, s.has_right_floors, s.right_ledge_wx, s.ceiling_bounce_uy, s.bottom_floor_uy,
		s.top_floor_uy)
end

local function default_true(v)
	if v == nil then
		return true
	end
	return v
end

function M.beam_span(uy, x_left, x_right, has_left_cap, has_right_cap, notches, power_notches)
	return {
		uy = uy or 192.0,
		x_left = x_left or 32.0,
		x_right = x_right or 424.0,
		has_left_cap = default_true(has_left_cap),
		has_right_cap = default_true(has_right_cap),
		notches = notches or {},
		power_notches = power_notches or {},
	}
end

function M.foundation_span(uy, x_left, x_right, has_left_cap, has_right_cap)
	return {
		uy = uy or 256.0,
		x_left = x_left or 32.0,
		x_right = x_right or 424.0,
		has_left_cap = default_true(has_left_cap),
		has_right_cap = default_true(has_right_cap),
	}
end

function M.door_def(wx, uy, is_power, opens_right)
	return { wx = wx or 80.0, uy = uy or 232.0, is_power = is_power or false, opens_right = default_true(opens_right) }
end

function M.item_def(item_type, pair_id, wx, uy, score_wx, score_uy, pickup_left_ext, pickup_right_ext)
	return {
		item_type = item_type or 0,
		pair_id = pair_id or 0,
		wx = wx or 0.0,
		uy = uy or 0.0,
		score_wx = score_wx or 0.0,
		score_uy = score_uy or 0.0,
		pickup_left_ext = pickup_left_ext or 5.0,
		pickup_right_ext = pickup_right_ext or 2.0,
	}
end

function M.bell_def(wx, uy)
	return { wx = wx or 0.0, uy = uy or 48.0 }
end

function M.trap_floor_def(column, uy)
	return { column = column or 0, uy = uy or 176.0 }
end

function M.decor_overlay(wx, uy, frame, trampoline_post)
	return { wx = wx or 0.0, uy = uy or 0.0, frame = frame or 0, trampoline_post = trampoline_post or false }
end

function M.mansion_layout()
	return {
		roof_image = "house/roof",
		roof_top_image = "",
		walls_image = "house/walls",
		beam_image = "house/beam",
		foundation_image = "house/foundation",
		foundation_caps_image = "house/foundation_caps",
		decor_image = "house/extra_tiles",
		roof_uy = 24.0,
		walls_uy = 64.0,
		left_wall_wx = 0.0,
		right_wall_wx = 448.0,
		world_width = 480.0,
		max_scroll_px = 232.0,
		num_floor_levels = 6,
		top_floor_uy = 80.0,
		bottom_floor_uy = 240.0,
		entry_shaft = 3,
		beams = {},
		foundations = {},
		floors = {},
		shafts = {},
		doors = {},
		items = {},
		bells = {},
		trap_floors = {},
		overlays = {},
	}
end

-- A deep copy (C++ copies a MansionLayout by value; the world changes its own copy).
function M.copy_layout(l)
	local c = {}
	for k, v in pairs(l) do -- scalar members; lists are copied below
		if type(v) ~= "table" then
			c[k] = v
		end
	end
	local function copy_list(list, copy_item)
		local out = {}
		for i, item in ipairs(list) do
			out[i] = copy_item(item)
		end
		return out
	end
	local function copy_flat(t)
		local o = {}
		for k, v in pairs(t) do
			o[k] = v
		end
		return o
	end
	local function copy_nums(t)
		local o = {}
		for i, v in ipairs(t) do
			o[i] = v
		end
		return o
	end
	c.beams = copy_list(l.beams, function(b)
		local o = copy_flat(b)
		o.notches = copy_nums(b.notches)
		o.power_notches = copy_nums(b.power_notches)
		return o
	end)
	for _, name in ipairs({ "foundations", "floors", "shafts", "doors", "items", "bells", "trap_floors", "overlays" }) do
		c[name] = copy_list(l[name], copy_flat)
	end
	return c
end

local beam, found, floor_seg, shaft, door, item =
	M.beam_span, M.foundation_span, M.floor_segment, M.shaft_def, M.door_def, M.item_def

function M.make_howto_layout()
	local layout = M.mansion_layout()
	layout.beams = {
		beam(64.0, 8.0, 448.0, false, false, {}, {}),
		beam(192.0, 32.0, 424.0, true, true, { 80.0, 128.0, 176.0, 224.0, 272.0, 320.0, 368.0 }, {}),
		beam(224.0, 32.0, 424.0, true, true, { 80.0, 128.0, 224.0, 272.0, 320.0, 368.0 }, { 176.0 }),
	}
	layout.foundations = { found(256.0, 32.0, 424.0) }
	layout.floors = {
		floor_seg(0, 240.0, 29.0, 412.0),
		floor_seg(1, 208.0, 29.0, 409.0),
		floor_seg(2, 176.0, 28.0, 409.0),
	}
	layout.shafts = {
		shaft(0, 6.0, 261.0, 28.0, 13.0, false, 0.0, true, 28.0),
		shaft(1, 422.0, 261.0, 28.0, 427.0, true, 412.0, false, 0.0),
	}
	layout.doors = {
		door(80.0, 232.0, false, true),
		door(160.0, 232.0, true, false),
	}
	layout.items = {
		item(0, 0, 193.0, 240.0, 205.0, 228.0, 5.0, 2.0),
		item(0, 0, 201.0, 208.0, 213.0, 196.0, 5.0, 2.0),
		item(1, 1, 241.0, 240.0, 253.0, 228.0, 5.0, 2.0),
		item(1, 1, 289.0, 240.0, 301.0, 228.0, 5.0, 2.0),
		item(2, 2, 385.0, 240.0, 397.0, 228.0, 6.0, 2.0),
		item(2, 2, 393.0, 208.0, 405.0, 196.0, 5.0, 2.0),
		item(3, 3, 337.0, 240.0, 349.0, 228.0, 5.0, 2.0),
		item(3, 3, 345.0, 208.0, 357.0, 196.0, 5.0, 2.0),
		item(4, 4, 249.0, 208.0, 261.0, 196.0, 5.0, 2.0),
		item(4, 4, 297.0, 208.0, 309.0, 196.0, 5.0, 2.0),
	}
	return layout
end

function M.make_round1_layout()
	local layout = M.mansion_layout()
	layout.beams = {
		beam(64.0, 8.0, 216.0, false, true, { 32.0, 80.0, 136.0, 168.0 }, {}),
		beam(64.0, 240.0, 448.0, true, false, { 280.0, 312.0, 416.0 }, { 368.0 }),
		beam(96.0, 32.0, 144.0, true, true, {}, { 80.0 }),
		beam(96.0, 168.0, 288.0, true, true, { 224.0 }, {}),
		beam(96.0, 312.0, 424.0, true, true, { 368.0 }, {}),
		beam(128.0, 32.0, 144.0, true, true, { 80.0 }, {}),
		beam(128.0, 168.0, 288.0, true, true, { 224.0 }, {}),
		beam(128.0, 312.0, 424.0, true, true, { 368.0 }, {}),
		beam(160.0, 32.0, 144.0, true, true, { 80.0 }, {}),
		beam(160.0, 168.0, 288.0, true, true, { 224.0 }, {}),
		beam(160.0, 312.0, 424.0, true, true, { 368.0 }, {}),
		beam(192.0, 32.0, 144.0, true, true, { 80.0 }, {}),
		beam(192.0, 168.0, 288.0, true, true, { 224.0 }, {}),
		beam(192.0, 312.0, 424.0, true, true, {}, { 368.0 }),
		beam(224.0, 32.0, 144.0, true, true, {}, { 80.0 }),
		beam(224.0, 168.0, 288.0, true, true, { 224.0 }, {}),
		beam(224.0, 312.0, 424.0, true, true, { 368.0 }, {}),
	}
	layout.foundations = {
		found(256.0, 32.0, 144.0, true, true),
		found(256.0, 168.0, 288.0, true, true),
		found(256.0, 312.0, 424.0, true, true),
		found(256.0, 456.0, 480.0, false, false),
	}
	for f = 0, 5 do
		local uy = 240.0 - f * 32.0
		local fl = layout.floors
		fl[#fl + 1] = floor_seg(f, uy, 26.0, 132.0)
		fl[#fl + 1] = floor_seg(f, uy, 162.0, 276.0)
		fl[#fl + 1] = floor_seg(f, uy, 306.0, 412.0)
	end
	layout.shafts = {
		shaft(0, 6.0, 261.0, 28.0, 11.0, false, 0.0, true, 26.0),
		shaft(1, 142.0, 261.0, 28.0, 147.0, true, 132.0, true, 162.0),
		shaft(2, 286.0, 261.0, 28.0, 291.0, true, 276.0, true, 306.0),
		shaft(3, 422.0, 261.0, 28.0, 427.0, true, 412.0, false, 0.0),
	}
	layout.doors = {
		door(352.0, 72.0, true, false),
		door(80.0, 72.0, false, true),
		door(224.0, 104.0, false, true),
		door(80.0, 104.0, true, true),
		door(352.0, 136.0, false, false),
		door(208.0, 168.0, false, false),
		door(80.0, 168.0, false, true),
		door(352.0, 200.0, true, false),
		door(208.0, 232.0, false, false),
		door(80.0, 232.0, true, true),
	}
	layout.items = {
		item(0, 0, 385.0, 80.0, 397.0, 68.0, 6.0, 2.0),
		item(0, 0, 193.0, 176.0, 205.0, 164.0, 6.0, 2.0),
		item(1, 1, 246.0, 144.0, 258.0, 132.0, 6.0, 2.0),
		item(1, 1, 339.0, 240.0, 351.0, 228.0, 6.0, 2.0),
		item(2, 2, 65.0, 80.0, 77.0, 68.0, 6.0, 2.0),
		item(2, 2, 257.0, 240.0, 269.0, 228.0, 6.0, 2.0),
		item(3, 3, 182.0, 112.0, 194.0, 100.0, 6.0, 2.0),
		item(3, 3, 49.0, 240.0, 61.0, 228.0, 6.0, 2.0),
		item(4, 4, 390.0, 144.0, 402.0, 132.0, 6.0, 2.0),
		item(4, 4, 49.0, 144.0, 61.0, 132.0, 6.0, 2.0),
	}
	return layout
end

-- Door layout of each round in a 16-round cycle; empty = bonus round. {wx, uy, is_power, opens_right}.
local T, F = true, false
local kRoundDoors = {
	{ { 352, 72, T, F }, { 80, 72, F, T }, { 224, 104, F, T }, { 80, 104, T, T }, { 352, 136, F, F },
		{ 208, 168, F, F }, { 80, 168, F, T }, { 352, 200, T, F }, { 208, 232, F, F }, { 80, 232, T, T } },
	{ { 352, 72, T, F }, { 32, 72, F, T }, { 264, 104, F, F }, { 208, 136, F, F }, { 80, 136, T, T },
		{ 312, 168, F, T }, { 80, 168, F, T }, { 352, 232, T, F }, { 224, 232, F, T }, { 80, 232, T, T } },
	{},
	{ { 352, 72, F, F }, { 80, 72, T, T }, { 360, 104, T, F }, { 32, 104, F, T }, { 360, 200, T, F },
		{ 352, 232, F, F }, { 80, 232, T, T } },
	{ { 128, 72, F, T }, { 360, 104, T, F }, { 72, 104, T, T }, { 32, 168, F, T }, { 400, 168, F, F },
		{ 360, 200, T, F }, { 72, 200, T, T }, { 352, 232, F, F }, { 112, 232, F, F } },
	{ { 352, 72, T, F }, { 80, 72, T, T }, { 400, 104, F, F }, { 360, 136, F, F }, { 32, 104, F, T },
		{ 360, 200, T, F }, { 280, 232, F, T }, { 80, 232, T, T } },
	{},
	{ { 360, 72, F, F }, { 400, 104, F, F }, { 32, 104, F, T }, { 360, 136, T, F }, { 72, 136, F, T },
		{ 376, 168, F, T }, { 72, 168, T, T }, { 184, 200, T, T }, { 360, 232, F, F }, { 72, 232, T, T } },
	{ { 360, 72, T, F }, { 376, 104, T, T }, { 72, 136, F, T }, { 376, 200, F, T }, { 168, 200, T, F },
		{ 32, 200, F, T }, { 208, 232, F, F }, { 72, 232, T, T } },
	{ { 56, 104, T, F }, { 360, 104, T, F }, { 72, 136, F, T }, { 376, 168, F, T }, { 168, 200, T, F },
		{ 32, 200, F, T }, { 208, 232, T, F } },
	{},
	{ { 264, 72, F, F }, { 80, 72, T, T }, { 280, 104, T, T }, { 152, 136, T, F }, { 280, 168, F, T },
		{ 280, 232, F, T }, { 168, 232, T, T } },
	{ { 352, 72, T, F }, { 128, 72, T, T }, { 312, 104, F, F }, { 120, 136, F, T }, { 280, 168, T, T },
		{ 32, 168, F, T }, { 280, 232, F, T }, { 152, 232, T, F } },
	{ { 280, 72, T, T }, { 168, 72, T, T }, { 280, 168, T, T }, { 152, 200, T, F } },
	{},
	{ { 352, 72, F, F }, { 80, 72, F, T }, { 208, 104, T, F }, { 352, 136, F, F }, { 264, 136, F, F },
		{ 80, 136, F, T }, { 224, 168, T, T }, { 312, 200, F, T }, { 32, 200, F, T }, { 352, 232, T, F },
		{ 80, 232, T, T } },
}
-- Check against the C++ table: the door counts per round.
do
	local counts = { 10, 10, 0, 7, 9, 8, 0, 10, 8, 7, 0, 7, 8, 4, 0, 11 }
	for i = 1, 16 do
		assert(#kRoundDoors[i] == counts[i], "kRoundDoors count")
	end
end

-- Floor map of each house, rows 6, 10, ..., 26.
local kHouseA = {
	"j###=#####=######=###=####*...x####=###=######=#####=###j...",
	"....x#####=######*...x######=######*...x######=#####*.......",
	"....x#####=######*...x######=######*...x######=#####*.......",
	"....x#####=######*...x######=######*...x######=#####*.......",
	"....x#####=######*...x######=######*...x######=#####*.......",
	"....x#####=######*...x######=######*...x######=#####*.......",
}
local kHouseB = {
	"|...x#####=#####=####=####*...x####=####=#####=#####*...|...",
	"....x####=####=###=#######*...x#######=###=####=####*.......",
	"....x####=####*...x#######*...x#######*...x####=####*.......",
	"....x####=####*...x#######=###=#######*...x####=####*.......",
	"....x####=####*...x#######*...x#######*...x####=####*.......",
	"....x#####=#####=####=####*...x####=####=#####=#####*.......",
}
local kHouseC = {
	"|...x####=####*...x########hhh########*...x####=####*...|...",
	"....x####=####*...x###################*...x####=####*.......",
	"....x####=####*...x###################*...x####=####*.......",
	"....x####=####*...x###################*...x####=####*.......",
	"....x####=####*...x####=##############*...x####=####*.......",
	"....x####=####*...x#########=#########*...x####=####*.......",
}
local kHouseD = {
	"|...x#####=#####=####=####*...x####=####=#####=#####*...|...",
	"....x######=###=#####=####*...x####=#####=###=######*.......",
	"....x######*...x#####=####*...x####=#####*...x######*.......",
	"j###=######*...x#####=####*...x####=#####*...x######=###j...",
	"....x######*...x#####=####*...x####=#####*...x######*.......",
	"....x######*...x#####=####*...x####=#####*...x######*.......",
}

-- {type, column, row}
local kTrA = { { 1, 52, 30 }, { 1, 35, 30 }, { 1, 17, 30 }, { 1, 0, 30 } }
local kTrA2 = { { 3, 52, 14 }, { 1, 52, 30 }, { 1, 35, 30 }, { 1, 17, 30 }, { 2, 0, 22 }, { 1, 0, 30 } }
local kTrB = { { 1, 52, 30 }, { 0, 38, 22 }, { 0, 26, 14 }, { 1, 26, 30 }, { 0, 14, 22 }, { 1, 0, 30 } }
local kTrC8 = { { 1, 52, 30 }, { 1, 38, 30 }, { 0, 26, 14 }, { 0, 26, 18 }, { 0, 26, 22 }, { 1, 14, 30 }, { 1, 0, 30 } }
local kTrC = { { 1, 52, 30 }, { 1, 38, 30 }, { 0, 26, 14 }, { 0, 26, 22 }, { 1, 14, 30 }, { 1, 0, 30 } }
local kTrD = { { 3, 52, 14 }, { 1, 52, 30 }, { 0, 41, 26 }, { 1, 26, 30 }, { 0, 11, 26 }, { 2, 0, 14 }, { 1, 0, 30 } }
local kTrD13 = { { 3, 52, 14 }, { 1, 52, 30 }, { 0, 41, 26 }, { 1, 26, 30 }, { 0, 26, 18 }, { 0, 11, 26 },
	{ 2, 0, 14 }, { 1, 0, 30 } }

local function round_trampolines(cycle_pos)
	if cycle_pos == 1 then return kTrA2 end
	if cycle_pos >= 3 and cycle_pos <= 5 then return kTrB end
	if cycle_pos == 7 then return kTrC8 end
	if cycle_pos == 8 or cycle_pos == 9 then return kTrC end
	if cycle_pos == 11 or cycle_pos == 13 then return kTrD end
	if cycle_pos == 12 then return kTrD13 end
	return kTrA
end

local function round_house(cycle_pos)
	if cycle_pos >= 3 and cycle_pos <= 5 then return kHouseB end
	if cycle_pos >= 7 and cycle_pos <= 9 then return kHouseC end
	if cycle_pos >= 11 and cycle_pos <= 13 then return kHouseD end
	return kHouseA
end

local kCols, kRows = 60, 32
local kLeftWallCol, kRightWallCol = 0, 56

local floor_chars = { ["#"] = true, ["="] = true, x = true, ["*"] = true, h = true, L = true, R = true, f = true }
local function is_floor_char(c)
	return floor_chars[c] == true
end

local function closes_shaft(c)
	return c ~= "."
end

local function col_wx(col)
	return 8.0 * col
end

local function row_uy(row)
	return 8.0 * row
end

-- grid[row][col], both 0-based keys.
local function build_house(layout, house, tramps)
	local grid = {}
	for r = 0, kRows - 1 do
		local row = {}
		for c = 0, kCols - 1 do
			row[c] = "."
		end
		grid[r] = row
	end
	for k = 0, 5 do
		local s = house[k + 1]
		for c = 0, kCols - 1 do
			grid[6 + 4 * k][c] = s:sub(c + 1, c + 1)
		end
	end
	for c = 0, kCols - 1 do
		grid[30][c] = "f"
	end
	local static_grid = {}
	for r = 0, kRows - 1 do
		local row = {}
		for c = 0, kCols - 1 do
			row[c] = grid[r][c]
		end
		static_grid[r] = row
	end
	for _, t in ipairs(tramps) do
		local row = grid[t[3]]
		row[t[2]] = "L"
		for k = 1, 3 do
			row[t[2] + k] = "T"
		end
		row[t[2] + 4] = "R"
	end
	local function at(row, col)
		return grid[row][col]
	end

	layout.beams = {}
	layout.overlays = {}
	for row = 6, 26, 4 do
		local c = 0
		while c < kCols do
			local ch = at(row, c)
			if ch == "L" or ch == "R" or not is_floor_char(ch) then
				c = c + 1
			else
				local a = c
				while c < kCols and is_floor_char(at(row, c)) and at(row, c) ~= "L" and at(row, c) ~= "R" do
					c = c + 1
				end
				local b = c - 1
				local bm = M.beam_span()
				bm.uy = row_uy(row) + 16.0
				bm.x_left = col_wx(a)
				bm.x_right = col_wx(b + 1)
				bm.has_left_cap = at(row, a) == "x"
				bm.has_right_cap = at(row, b) == "*"
				for k = a, b do
					if at(row, k) == "=" then
						bm.notches[#bm.notches + 1] = col_wx(k)
					elseif at(row, k) == "h" then
						layout.overlays[#layout.overlays + 1] = M.decor_overlay(col_wx(k), bm.uy, 7)
					end
				end
				layout.beams[#layout.beams + 1] = bm
			end
		end
		for _, col in ipairs({ kLeftWallCol, kRightWallCol }) do
			local ch = static_grid[row][col]
			local plain = (row == 6) and "j" or "."
			if ch ~= plain then
				if ch == "j" then
					layout.overlays[#layout.overlays + 1] =
						M.decor_overlay(col_wx(col), row_uy(row) + 16.0, col == kLeftWallCol and 4 or 5)
				elseif ch == "|" then
					layout.overlays[#layout.overlays + 1] = M.decor_overlay(col_wx(col), row_uy(row) + 16.0, 6)
				end
			end
		end
	end

	layout.foundations = {}
	do
		local c = 0
		while c < kCols do
			if at(30, c) == "T" or c == kLeftWallCol or c == kRightWallCol then
				c = c + 1
			else
				local a = c
				while c < kCols and at(30, c) ~= "T" and c ~= kRightWallCol do
					c = c + 1
				end
				local b = c - 1
				layout.foundations[#layout.foundations + 1] =
					M.foundation_span(row_uy(30) + 16.0, col_wx(a), col_wx(b + 1), at(30, a) == "R", at(30, b) == "L")
			end
		end
	end

	local sorted = {}
	for i, t in ipairs(tramps) do
		sorted[i] = t
	end
	table.sort(sorted, function(l, r)
		if l[2] ~= r[2] then
			return l[2] < r[2]
		end
		return l[3] < r[3]
	end)
	layout.shafts = {}
	local top_row = 30
	local kPostFrames = { [0] = { 0, 1 }, { 0, 1 }, { 2, 1 }, { 0, 3 } }
	for _, t in ipairs(sorted) do
		local t_type, t_col, t_row = t[1], t[2], t[3]
		local g = t_col + 1
		local row = t_row
		local ceiling_row = 2
		local top = t_row
		local left, right = false, false
		while row >= 6 do
			if row ~= t_row then
				local closed = false
				for k = 0, 2 do
					closed = closed or closes_shaft(at(row, g + k))
				end
				if closed then
					ceiling_row = row
					break
				end
			end
			top = row
			left = left or (g - 1 > kLeftWallCol and is_floor_char(at(row, g - 1)))
			right = right or (g + 3 < kRightWallCol and is_floor_char(at(row, g + 3)))
			row = row - 4
		end
		top_row = min(top_row, top)
		local sh = M.shaft_def()
		sh.id = #layout.shafts
		sh.tramp_wx = col_wx(t_col) + 6.0
		sh.tramp_uy = row_uy(t_row) + 21.0
		sh.tramp_w = 28.0
		sh.actor_center_wx = col_wx(t_col) + 11.0
		sh.has_left_floors = left
		sh.left_ledge_wx = left and (col_wx(g) - 12.0) or 0.0
		sh.has_right_floors = right
		sh.right_ledge_wx = right and (col_wx(g) + 18.0) or 0.0
		local open_gable_ceiling = ceiling_row == 2 and
			(house == kHouseD or (house == kHouseC and (t_col <= 2 or t_col >= 50)))
		sh.ceiling_bounce_uy = open_gable_ceiling and 40.0 or (row_uy(ceiling_row) + 28.0)
		sh.bottom_floor_uy = row_uy(t_row)
		sh.top_floor_uy = row_uy(top)
		layout.shafts[#layout.shafts + 1] = sh
		if t_type ~= 1 then
			local pf = kPostFrames[t_type]
			layout.overlays[#layout.overlays + 1] = M.decor_overlay(col_wx(t_col), row_uy(t_row) + 16.0, pf[1], true)
			layout.overlays[#layout.overlays + 1] = M.decor_overlay(col_wx(t_col + 4), row_uy(t_row) + 16.0, pf[2], true)
		end
	end
	layout.entry_shaft = 0
	for _, sh in ipairs(layout.shafts) do
		local best = layout.shafts[layout.entry_shaft + 1]
		if sh.bottom_floor_uy > best.bottom_floor_uy
			or (sh.bottom_floor_uy == best.bottom_floor_uy and sh.tramp_wx > best.tramp_wx) then
			layout.entry_shaft = sh.id
		end
	end

	layout.floors = {}
	local level = 0
	local row = 30
	while row >= top_row do
		local c = kLeftWallCol + 1
		while c < kRightWallCol do
			local ch = at(row, c)
			if ch == "T" or not is_floor_char(ch) then
				c = c + 1
			else
				local a = c
				while c < kRightWallCol and at(row, c) ~= "T" and is_floor_char(at(row, c)) do
					c = c + 1
				end
				local b = c - 1
				local x_min = (a == kLeftWallCol + 1) and 6.0 or (col_wx(a) - 6.0)
				local x_max = (b == kRightWallCol - 1) and 434.0 or (col_wx(b + 1) - 12.0)
				layout.floors[#layout.floors + 1] = M.floor_segment(level, row_uy(row), x_min, x_max)
			end
		end
		row = row - 4
		level = level + 1
	end
	layout.num_floor_levels = level
	layout.top_floor_uy = row_uy(top_row)
	layout.bottom_floor_uy = row_uy(30)
end

local function hinge_x(door)
	return door.opens_right and door.wx or door.wx + 16.0
end

local function add_power_notches(layout)
	for _, b in ipairs(layout.beams) do
		b.power_notches = {}
	end
	for _, d in ipairs(layout.doors) do
		if d.is_power then
			local hinge_wx = hinge_x(d)
			for _, b in ipairs(layout.beams) do
				if abs(b.uy - (d.uy - 8.0)) < 0.5 and hinge_wx >= b.x_left and hinge_wx < b.x_right then
					local kept = {}
					for _, x in ipairs(b.notches) do
						if not (abs(x - hinge_wx) < 0.5) then
							kept[#kept + 1] = x
						end
					end
					b.notches = kept
					b.power_notches[#b.power_notches + 1] = hinge_wx
				end
			end
		end
	end
end

-- On respawn, change the door and its matching notch on the world's copy.
function M.spend_power_door(layout, door)
	door.is_power = false
	local hinge_wx = hinge_x(door)
	for _, beam in ipairs(layout.beams) do
		if abs(beam.uy - (door.uy - 8.0)) < 0.5 then
			for i, x in ipairs(beam.power_notches) do
				if abs(x - hinge_wx) < 0.5 then
					table.remove(beam.power_notches, i)
					beam.notches[#beam.notches + 1] = hinge_wx
					table.sort(beam.notches)
					break
				end
			end
		end
	end
end

function M.shaft_serves_floor(s, uy)
	return uy >= s.top_floor_uy - 2.0 and uy <= s.bottom_floor_uy + 2.0
end

function M.shaft_has_floor_on_side(sh, dir)
	if dir < 0 then
		return sh.has_left_floors
	end
	return sh.has_right_floors
end

function M.find_ledge_shaft(layout, wx, uy, move_dir, offset_x)
	for _, s in ipairs(layout.shafts) do
		if M.shaft_serves_floor(s, uy) then
			if move_dir < 0 and s.has_right_floors and abs(wx - (s.right_ledge_wx + offset_x)) <= 3.0 then
				return s
			end
			if move_dir > 0 and s.has_left_floors and abs(wx - (s.left_ledge_wx + offset_x)) <= 3.0 then
				return s
			end
		end
	end
	return nil
end

-- Return the zero-based segment index, or -1 if this side has no exit.
function M.find_exit_floor_segment(layout, sh, dir, target_uy)
	if not M.shaft_has_floor_on_side(sh, dir) then
		return -1
	end
	for i, f in ipairs(layout.floors) do
		if abs(f.uy - target_uy) <= 2.0 then
			if dir < 0 and abs(f.x_max - sh.left_ledge_wx) <= 4.0 then
				return i - 1
			end
			if dir > 0 and abs(f.x_min - sh.right_ledge_wx) <= 4.0 then
				return i - 1
			end
		end
	end
	return -1
end

-- Read-only for the current step. Borrow the shaft until a torn trampoline
-- actually joins it to an upper section. Never write through to the layout.
function M.rise_shaft_view(layout, shaft_idx, trampolines)
	local base = layout.shafts[shaft_idx + 1]
	local merged = base
	local n = min(#layout.shafts, #trampolines)
	while true do
		local upper = nil
		for i = 1, n do
			if trampolines[i]:is_broken() then
				local cand = layout.shafts[i]
				if abs(cand.actor_center_wx - merged.actor_center_wx) <= 3.0
					and abs(cand.bottom_floor_uy - (merged.top_floor_uy - 32.0)) <= 2.0 then
					upper = cand
					break
				end
			end
		end
		if upper == nil then
			break
		end
		if merged == base then merged = M.copy_shaft(base) end
		merged.ceiling_bounce_uy = upper.ceiling_bounce_uy
		merged.top_floor_uy = upper.top_floor_uy
		if upper.has_left_floors then
			merged.has_left_floors = true
			merged.left_ledge_wx = upper.left_ledge_wx
		end
		if upper.has_right_floors then
			merged.has_right_floors = true
			merged.right_ledge_wx = upper.right_ledge_wx
		end
	end
	return merged
end

-- Preserve the independent copy for callers that keep or edit the result.
function M.effective_rise_shaft(layout, shaft_idx, trampolines)
	local sh = M.rise_shaft_view(layout, shaft_idx, trampolines)
	if sh == layout.shafts[shaft_idx + 1] then return M.copy_shaft(sh) end
	return sh
end

-- Returns landing uy (-1 = falls into a shaft) and the shaft index (0-based): shaft_in when unchanged.
function M.drop_landing_uy(layout, wx, from_uy, shaft_in)
	local shaft_out = shaft_in
	local best = -1.0
	for _, f in ipairs(layout.floors) do
		if f.uy + 1e-6 >= from_uy and wx >= f.x_min - 1e-6 and wx <= f.x_max + 1e-6
			and (best < 0.0 or f.uy < best) then
			best = f.uy
		end
	end
	local best_shaft_top = 1e9
	for _, s in ipairs(layout.shafts) do
		if abs(wx - s.actor_center_wx) <= s.tramp_w * 0.5 and s.bottom_floor_uy + 1e-6 >= from_uy
			and s.top_floor_uy < best_shaft_top and (best < 0.0 or s.bottom_floor_uy < best) then
			best_shaft_top = s.top_floor_uy
			shaft_out = s.id
		end
	end
	if best_shaft_top < 1e9 then
		return -1.0, shaft_out
	end
	return best, shaft_out
end

local kRoofs = {
	{ "house/roof_blue", "house/roof", "house/roof_green" },
	{ "house/roof_attic_blue", "house/roof_attic_red", "house/roof_attic_green" },
	{ "house/roof_bell_blue", "house/roof_bell_red", "house/roof_bell_green" },
	{ "house/roof_twin_blue", "house/roof_twin_red", "house/roof_twin_green" },
}
local kRoundTrapFloors = {
	{ { 38, 80.0 }, { 6, 176.0 } },
	{ { 46, 144.0 }, { 18, 144.0 } },
	{ { 37, 112.0 }, { 9, 144.0 } },
}

function M.make_round_layout(round_number)
	local layout = M.make_round1_layout()
	local cycle_pos = band(round_number - 1, 15)

	local round_doors = kRoundDoors[cycle_pos + 1]
	if #round_doors > 0 then
		layout.doors = {}
		for i, d in ipairs(round_doors) do
			layout.doors[i] = M.door_def(d[1] + 0.0, d[2] + 0.0, d[3], d[4])
		end
	end
	build_house(layout, round_house(cycle_pos), round_trampolines(cycle_pos))

	local house_idx = band(rshift(cycle_pos + 1, 2), 3)
	local colour = band(cycle_pos + 1, 3)
	layout.roof_image = kRoofs[house_idx + 1][(colour < 3 and colour or 0) + 1]
	layout.roof_top_image = (house_idx == 3) and (layout.roof_image .. "_top") or ""

	if cycle_pos >= 7 and cycle_pos <= 9 then
		layout.bells = { M.bell_def(12.0, 48.0), M.bell_def(428.0, 48.0) }
	end
	if cycle_pos >= 11 and cycle_pos <= 13 then
		for _, def in ipairs(kRoundTrapFloors[cycle_pos - 11 + 1]) do
			layout.trap_floors[#layout.trap_floors + 1] = M.trap_floor_def(def[1], def[2])
		end
	end

	add_power_notches(layout)
	return layout
end

return M
