-- The on-screen controls: where they sit in windows of many shapes, and what they hold. Run by
-- support_test.lua.

local touch_layout = require "mappy.support.touch_layout"
local touch_controls = require "mappy.support.touch_controls"

local M = {}

local WINDOWS = {
	{ 412, 840 }, { 1080, 2400 }, { 375, 667 }, { 390, 663 }, { 320, 568 }, { 768, 1024 }, { 600, 600 },
	{ 840, 412 }, { 2400, 1080 }, { 667, 375 }, { 663, 390 }, { 568, 320 }, { 1024, 768 }, { 1200, 1100 },
}

local function box(c) return { c.x - c.w / 2, c.y - c.h / 2, c.x + c.w / 2, c.y + c.h / 2 } end

local function apart(a, b)
	return a[3] <= b[1] or b[3] <= a[1] or a[4] <= b[2] or b[4] <= a[2]
end

local function test_layout(check)
	for _, win in ipairs(WINDOWS) do
		local name = win[1] .. "x" .. win[2] .. ": "
		local at = touch_layout.compute(win[1], win[2])
		local p = at.picture
		local boxes = { picture = { p.x, p.y, p.x + p.w, p.y + p.h },
			stick = box(at.stick), door = box(at.door), menu = box(at.menu) }
		local names = { "picture", "stick", "door", "menu" }
		for i, a in ipairs(names) do
			local b = boxes[a]
			check(b[1] >= -0.01 and b[2] >= -0.01 and b[3] <= win[1] + 0.01 and b[4] <= win[2] + 0.01,
				name .. a .. " is inside the window")
			for j = i + 1, #names do
				check(apart(b, boxes[names[j]]), name .. a .. " is clear of " .. names[j])
			end
		end
		check(math.abs(p.w / p.h - 224 / 288) < 0.01, name .. "the picture keeps its shape")
		check(at.stick.x < win[1] / 2 and at.door.x > win[1] / 2, name .. "stick left, door right")
	end
	-- A camera hole or rounded corners: the same layout inside the rest of the window.
	for _, win in ipairs(WINDOWS) do
		local e = { left = 11, top = 90, right = 7, bottom = 48 }
		local at = touch_layout.compute(win[1] + 18, win[2] + 138, e)
		local plain = touch_layout.compute(win[1], win[2])
		for _, n in ipairs({ "picture", "stick_area", "stick", "door", "menu" }) do
			check(at[n].x == plain[n].x + 11 and at[n].y == plain[n].y + 90 and at[n].w == plain[n].w
				and at[n].h == plain[n].h, win[1] .. "x" .. win[2] .. ": " .. n .. " stays out of the unsafe edges")
		end
	end
	-- The layout the owner agreed to: full width standing up, full height lying down.
	check(touch_layout.compute(412, 840).picture.w == 412, "standing up the picture is as wide as the phone")
	check(touch_layout.compute(840, 412).picture.h == 412, "lying down the picture is as high as the phone")
end

local function held(t, dt, menu_open)
	local got, names = t:evaluate(dt or 0.0165, menu_open), {}
	for _, n in ipairs({ "p1_left", "p1_right", "p1_button", "start1" }) do
		if got.controls[n] then names[#names + 1] = n end
	end
	if got.menu then names[#names + 1] = "menu" end
	if got.menu_up then names[#names + 1] = "up" end
	if got.menu_down then names[#names + 1] = "down" end
	return table.concat(names, " ")
end

local function test_stick(check)
	local at = touch_layout.compute(412, 840)
	local t = touch_controls.new()
	local function press(x, y)
		return t:stick_input(at, 0, x, y, true, false)
	end
	check(not press(100, 500), "the picture is not a stick")
	check(not press(206, 815), "the right half is not a stick")
	check(not press(190, 590), "MENU takes priority")
	check(press(40, 815) and held(t) == "", "a press outside the old base starts neutral")
	t:stick_input(at, 0, 340, 415)
	check(t.x == 0.6 and t.y == 0.8, "a long drag stops at the rim")
	t:stick_input(at, 0, 340, 415, false, true)
	check(t.cx == 40 and t.cy == 815 and held(t) == "", "release leaves the base at the press point")
	check(t.x == 0 and t.y == 0 and not t.stick_id, "release centres the knob and frees the stick")
	held(t, 1)
	t:stick_input(at, 1, at.menu.x - 10, at.menu.y, true, true)
	t:stick_input(at, 1, at.door.x, at.door.y, true, true)
	check(t.cx == 40 and t.cy == 815, "idle time and button taps keep the last base")
	check(t:stick_input(at, 0, 110, 815, true, true) and held(t) == ""
		and t.cx == 110 and t.cy == 815 and not t.stick_id, "a quick tap moves only the base")
	check(press(150, 645) and t.cx == 150 and t.cy == 645 and held(t) == "", "next press moves the base")
	t:clear()
	check(not t.stick_id and not t.cx and not t.cy, "resize clears the old centre")
end

local function test_controls(check)
	local t = touch_controls.new()
	local function want(text, what, dt, menu_open)
		local got = held(t, dt, menu_open)
		check(got == text, string.format("touch: %s: want '%s' got '%s'", what, text, got))
	end
	want("", "nothing touched")
	local at = touch_layout.compute(412, 840)
	at.travel = 100
	t:stick_input(at, 0, 100, 700, true)
	local function push(x, y)
		t:stick_input(at, 0, 100 + x * at.travel, 700 - y * at.travel)
	end
	push(0.29, 0)
	want("", "a push under 0.30")
	push(0.30, 0)
	want("p1_right", "a push of 0.30")
	push(0.23, 0)
	want("p1_right", "still held at 0.23")
	push(0.21, 0)
	want("", "let go under 0.22")
	push(-1, 0)
	want("p1_left", "left")
	push(-0.6, 0.8)
	want("p1_left up", "a steep push still walks during play")
	want("up", "in the menu only the stronger way counts", nil, true)
	push(0.8, -0.6)
	want("p1_right", "in the menu, across", nil, true)
	push(0, 0)
	want("", "stick let go")
	-- A tap shorter than a simulation step is still seen, and ends.
	t:press("door")
	t:release("door")
	want("p1_button", "a very short tap")
	want("p1_button", "it stays down a moment", 0.04)
	want("", "and ends")
	t:press("menu")
	want("menu", "MENU is not Start", 1)
	want("menu", "for as long as it is held", 1)
	push(1, 0)
	t:press("door")
	want("p1_right p1_button menu", "all at once")
	t:clear()
	want("", "cleared")
end

function M.run(check)
	test_layout(check)
	test_stick(check)
	test_controls(check)
end

return M
