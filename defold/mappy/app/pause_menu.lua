-- the pause dialog over any frozen
-- screen (windowed game only). END GAME is listed only while there is a game to end.
-- With the round map, MAP and RESET ask once more before they act. Items and actions are 0-based numbers as in the C++ enums.

local constants = require "mappy.core.constants"
local dc = require "mappy.core.draw_commands"
local hud_lib = require "mappy.core.hud"

local kRefW, kRefH = constants.kRefW, constants.kRefH
local c = constants.colors

local M = {}

M.Item = { Resume = 0, EndGame = 1, Quit = 2, Map = 3, Reset = 4, No = 5, Yes = 6 }
M.Action = { None = "none", Resume = "resume", EndGame = "end_game", Quit = "quit", Reset = "reset" }

local kPlayfieldTopY = 16.0
local kPlayfieldHeight = 256.0
local kBoxX, kBoxY, kBoxW = 40.0, 84.0, 144.0
local kBoxBaseH, kBoxItemH = 48.0, 24.0
local kHeaderCol, kHeaderRow = 8, 13
local kItemCol, kFirstItemRow, kItemRowStride = 11, 16, 3
local kCursorX = 68.0

local kBackdropColor = dc.rgba(0, 0, 0, 150)
local kBoxFillColor = dc.rgba(0, 0, 0, 232)
local kOuterBorderColor = dc.rgba(c.kBlue.r, c.kBlue.g, c.kBlue.b, 255)
local kInnerBorderColor = dc.rgba(c.kCyan.r, c.kCyan.g, c.kCyan.b, 255)
local kItemLabels = { [M.Item.Resume] = "RESUME", [M.Item.EndGame] = "END GAME", [M.Item.Quit] = "QUIT",
	[M.Item.Map] = "MAP", [M.Item.Reset] = "RESET", [M.Item.No] = "NO", [M.Item.Yes] = "YES" }
local kGameItems = { M.Item.Resume, M.Item.EndGame, M.Item.Quit }
local kOtherItems = { M.Item.Resume, M.Item.Quit }
local kRoundItems = { M.Item.Resume, M.Item.Map, M.Item.Quit }
local kMapItems = { M.Item.Resume, M.Item.Reset, M.Item.Quit }
local kAskItems = { M.Item.No, M.Item.Yes }
local kQuestions = { [M.Item.Map] = "LEAVE THIS ROUND?", [M.Item.Reset] = "ERASE ALL DATA?" }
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
	return setmetatable({ open_ = false, items_ = kGameItems, selected_ = 0 }, PauseMenu)
end

function PauseMenu:is_open() return self.open_ end
function PauseMenu:selected() return self.items_[self.selected_ + 1] end
function PauseMenu:selected_index() return self.selected_ end

-- kind: true for a game that can end, "round" for a round of the map, "map" for the map, or nil.
function PauseMenu:open(kind)
	self.open_ = true
	self.asking_ = nil
	self.whole_picture_ = kind == "map" -- The map has no lines of scores around it to keep bright.
	self.items_ = kind == "round" and kRoundItems or kind == "map" and kMapItems or kind and kGameItems or kOtherItems
	self.selected_ = 0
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
		local chosen = self:selected()
		if kQuestions[chosen] then
			self.asking_, self.items_, self.selected_ = chosen, kAskItems, 0
			return M.Action.None
		elseif chosen == M.Item.No then
			-- Back to the item that asked.
			self.items_ = self.asking_ == M.Item.Map and kRoundItems or kMapItems
			self.asking_, self.selected_ = nil, 1
			return M.Action.None
		elseif chosen == M.Item.Yes then
			local asked = self.asking_
			self:close()
			return asked == M.Item.Map and M.Action.EndGame or M.Action.Reset
		end
		self:close()
		if chosen == M.Item.Resume then
			return M.Action.Resume
		elseif chosen == M.Item.EndGame then
			return M.Action.EndGame
		end
		return M.Action.Quit
	end
	local count = #self.items_
	if inp.up_pressed and not inp.down_pressed then
		self.selected_ = (self.selected_ + count - 1) % count
	elseif inp.down_pressed and not inp.up_pressed then
		self.selected_ = (self.selected_ + 1) % count
	end
	return M.Action.None
end

function PauseMenu:append_draw_commands(out)
	if not self.open_ then
		return
	end
	local rects = out.overlay_rects
	local box_h = kBoxBaseH + #self.items_ * kBoxItemH
	if self.whole_picture_ then
		rects[#rects + 1] = rect(0.0, 0.0, 1.0, 1.0, kBackdropColor)
	else
		rects[#rects + 1] = rect(0.0, kPlayfieldTopY / kRefH, 1.0, kPlayfieldHeight / kRefH, kBackdropColor)
	end
	rects[#rects + 1] = rect(kBoxX / kRefW, kBoxY / kRefH, kBoxW / kRefW, box_h / kRefH, kBoxFillColor)
	push_border_rects(rects, kBoxX, kBoxY, kBoxW, box_h, kOuterBorderColor)
	push_border_rects(rects, kBoxX + 2.0, kBoxY + 2.0, kBoxW - 4.0, box_h - 4.0, kInnerBorderColor)
	local question = self.asking_ and kQuestions[self.asking_]
	hud_lib.put_grid_text(out.overlay_texts, question and (28 - #question) / 2 or kHeaderCol, kHeaderRow, c.kRed,
		question or kHeader)
	for i = 0, #self.items_ - 1 do
		local row = kFirstItemRow + i * kItemRowStride
		local color = (i == self.selected_) and c.kYellow or c.kIceWhite
		hud_lib.put_grid_text(out.overlay_texts, kItemCol, row, color, kItemLabels[self.items_[i + 1]])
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
