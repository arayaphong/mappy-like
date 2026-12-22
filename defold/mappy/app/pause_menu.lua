-- Port of reimpl/src/app/pause_menu.hpp / pause_menu.cpp: the in-game pause dialog over the frozen
-- play screen (windowed game only). Items and actions are 0-based numbers as in the C++ enums.

local constants = require "mappy.core.constants"
local dc = require "mappy.core.draw_commands"
local hud_lib = require "mappy.core.hud"

local kRefW, kRefH = constants.kRefW, constants.kRefH
local c = constants.colors

local M = {}

M.Item = { Resume = 0, EndGame = 1, Quit = 2 }
M.Action = { None = "none", Resume = "resume", EndGame = "end_game", Quit = "quit" }

local kItemCount = 3
local kPlayfieldTopY = 16.0
local kPlayfieldHeight = 256.0
local kBoxX, kBoxY, kBoxW, kBoxH = 40.0, 84.0, 144.0, 120.0
local kHeaderCol, kHeaderRow = 8, 13
local kItemCol, kFirstItemRow, kItemRowStride = 11, 16, 3
local kCursorX = 68.0

local kBackdropColor = dc.rgba(0, 0, 0, 150)
local kBoxFillColor = dc.rgba(0, 0, 0, 232)
local kOuterBorderColor = dc.rgba(c.kBlue.r, c.kBlue.g, c.kBlue.b, 255)
local kInnerBorderColor = dc.rgba(c.kCyan.r, c.kCyan.g, c.kCyan.b, 255)
local kItemLabels = { "RESUME", "END GAME", "QUIT" }
local kHeader = "\226\148\128\226\148\128 PAUSED \226\148\128\226\148\128"

local function rect(x, y, w, h, color)
	local r = dc.rect_cmd()
	r.rel_x, r.rel_y, r.rel_w, r.rel_h, r.color = x, y, w, h, color
	return r
end

local function push_border_rects(dst, x, y, w, h, color)
	dst[#dst + 1] = rect(x / kRefW, y / kRefH, w / kRefW, 1.0 / kRefH, color)
	dst[#dst + 1] = rect(x / kRefW, (y + h - 1.0) / kRefH, w / kRefW, 1.0 / kRefH, color)
	dst[#dst + 1] = rect(x / kRefW, y / kRefH, 1.0 / kRefW, h / kRefH, color)
	dst[#dst + 1] = rect((x + w - 1.0) / kRefW, y / kRefH, 1.0 / kRefW, h / kRefH, color)
end

-- PauseMenuInput: up_pressed, down_pressed, confirm_pressed, cancel_pressed.
function M.input()
	return { up_pressed = false, down_pressed = false, confirm_pressed = false, cancel_pressed = false }
end

local PauseMenu = {}
PauseMenu.__index = PauseMenu

function PauseMenu.new()
	return setmetatable({ open_ = false, selected_ = M.Item.Resume }, PauseMenu)
end

function PauseMenu:is_open() return self.open_ end
function PauseMenu:selected() return self.selected_ end
function PauseMenu:selected_index() return self.selected_ end

function PauseMenu:open()
	self.open_ = true
	self.selected_ = M.Item.Resume
end

function PauseMenu:close()
	self.open_ = false
end

function PauseMenu:handle_input(inp)
	if not self.open_ then
		return M.Action.None
	end
	if inp.cancel_pressed then
		self:close()
		return M.Action.Resume
	end
	if inp.confirm_pressed then
		local chosen = self.selected_
		self:close()
		if chosen == M.Item.Resume then
			return M.Action.Resume
		elseif chosen == M.Item.EndGame then
			return M.Action.EndGame
		end
		return M.Action.Quit
	end
	if inp.up_pressed and not inp.down_pressed then
		self.selected_ = (self.selected_ + kItemCount - 1) % kItemCount
	elseif inp.down_pressed and not inp.up_pressed then
		self.selected_ = (self.selected_ + 1) % kItemCount
	end
	return M.Action.None
end

-- A tap or click at x, y of the picture (0..224, 0..288): on an item it chooses the item.
function PauseMenu:tap(x, y)
	if not self.open_ or x < kBoxX or x >= kBoxX + kBoxW then
		return M.Action.None
	end
	-- Each item answers half a row stride above and below the middle of its text.
	local half = kItemRowStride * 8.0 / 2.0
	for i = 0, kItemCount - 1 do
		local middle = (kFirstItemRow + i * kItemRowStride) * 8.0 + 4.0
		if y >= middle - half and y < middle + half then
			self.selected_ = i
			local choose = M.input()
			choose.confirm_pressed = true
			return self:handle_input(choose)
		end
	end
	return M.Action.None
end

function PauseMenu:append_draw_commands(out)
	if not self.open_ then
		return
	end
	local rects = out.overlay_rects
	rects[#rects + 1] = rect(0.0, kPlayfieldTopY / kRefH, 1.0, kPlayfieldHeight / kRefH, kBackdropColor)
	rects[#rects + 1] = rect(kBoxX / kRefW, kBoxY / kRefH, kBoxW / kRefW, kBoxH / kRefH, kBoxFillColor)
	push_border_rects(rects, kBoxX, kBoxY, kBoxW, kBoxH, kOuterBorderColor)
	push_border_rects(rects, kBoxX + 2.0, kBoxY + 2.0, kBoxW - 4.0, kBoxH - 4.0, kInnerBorderColor)
	hud_lib.put_grid_text(out.overlay_texts, kHeaderCol, kHeaderRow, c.kRed, kHeader)
	for i = 0, kItemCount - 1 do
		local row = kFirstItemRow + i * kItemRowStride
		local color = (i == self.selected_) and c.kYellow or c.kIceWhite
		hud_lib.put_grid_text(out.overlay_texts, kItemCol, row, color, kItemLabels[i + 1])
	end
	local cursor = dc.image_cmd()
	cursor.image = "ui/life_badge"
	cursor.rel_x = kCursorX / kRefW
	cursor.rel_y = ((kFirstItemRow + self.selected_ * kItemRowStride) * 8.0 - 4.0) / kRefH
	local imgs = out.overlay_images
	imgs[#imgs + 1] = cursor
end

M.PauseMenu = PauseMenu
return M
