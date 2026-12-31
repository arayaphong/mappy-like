-- the TOP 5 table helpers, the
-- board drawing (also used by the name entry) and the attract scene (M.Top5Scene).

local constants = require "mappy.core.constants"
local dc = require "mappy.core.draw_commands"
local hud_lib = require "mappy.core.hud"

local kSimStepSec, kTimeEpsilon = constants.kSimStepSec, constants.kTimeEpsilon
local kRefW, kRefH = constants.kRefW, constants.kRefH
local c = constants.colors
local abs, floor, max = math.abs, math.floor, math.max

local M = {}

-- HighScoreEntry.
function M.entry(score, round, name)
	return { score = score or 0, round = round or 1, name = name or "" }
end

-- std::array<HighScoreEntry, 5> copy (the C++ table is a value).
function M.copy_entries(entries)
	local out = {}
	for i = 1, 5 do
		local e = entries[i]
		out[i] = M.entry(e.score, e.round, e.name)
	end
	return out
end

function M.default_top5_entries()
	return {
		M.entry(20000, 3, "BEH"),
		M.entry(19870, 3, "UHO"),
		M.entry(17560, 2, "HOY"),
		M.entry(12130, 2, "DAP"),
		M.entry(10320, 1, "PYA"),
	}
end

-- Puts a finished game's score into the table (at or above the fifth score), above every entry
-- it is not below, with blank initials "...". Returns its rank 0-4, or -1.
-- entries is a Lua array: rank r is entries[r + 1].
function M.insert_high_score(entries, score, round)
	if score < entries[5].score then
		return -1
	end
	local rank = 4
	while rank > 0 and score >= entries[rank].score do
		local e = entries[rank]
		entries[rank + 1] = M.entry(e.score, e.round, e.name)
		rank = rank - 1
	end
	entries[rank + 1] = M.entry(score, round, "...")
	return rank
end

local function image(list, name, frame_index, frame_w, x, y, src_h)
	local cmd = dc.image_cmd()
	cmd.image = name
	cmd.frame_index = frame_index or 0
	if frame_w then
		cmd.frame_w = frame_w
	end
	if src_h then
		cmd.src_h = src_h
	end
	cmd.rel_x = x / kRefW
	cmd.rel_y = y / kRefH
	list[#list + 1] = cmd
end

-- The empty mansion with the blue roof, shifted right by dx pixels.
function M.emit_house(out, dx)
	image(out.fg_images, "house/top5_roof", 0, nil, 3.0 + dx, 24.0)
	image(out.bg_images, "house/walls", 0, 8, 3.0 + dx, 64.0, 192)
	image(out.bg_images, "house/walls", 1, 8, 211.0 + dx, 64.0, 192)
	for i = 0, 24 do
		image(out.bg_images, "house/beam", 1, 8, 11.0 + i * 8.0 + dx, 64.0)
	end
	image(out.bg_images, "house/foundation_caps", 0, 8, -5.0 + dx, 256.0)
	image(out.bg_images, "house/foundation", 0, 216, 3.0 + dx, 256.0)
	image(out.bg_images, "house/foundation_caps", 1, 8, 219.0 + dx, 256.0)
end

-- The TOP 5 board (blue-roof mansion, headings, the five rows) shifted right by dx pixels.
-- row_colors is a 1-based array of 5 colours; skip_name_row (0-based) leaves that row's initials out.
function M.emit_top5_board(out, entries, dx, row_colors, skip_name_row)
	skip_name_row = skip_name_row or -1
	M.emit_house(out, dx)

	local function put_top5_text(col, row, color, text)
		out.bg_texts[#out.bg_texts + 1] = dc.text_cmd(text, (3.0 + col * 8.0 + dx) / kRefW, (row * 8.0) / kRefH, color)
	end
	put_top5_text(8, 12, c.kRed, "\226\148\128\226\148\128 TOP 5 \226\148\128\226\148\128")
	put_top5_text(7, 15, c.kCream, "SCORE  RND  NAME")
	for i = 0, #entries - 1 do
		local e = entries[i + 1]
		local row = 17 + i * 3
		local col = row_colors[i + 1]
		local score_str = tostring(e.score)
		local rnd_str = tostring(e.round)
		put_top5_text(3, row, col, tostring(i + 1))
		put_top5_text(max(4, 12 - #score_str), row, col, score_str)
		put_top5_text(max(13, 17 - #rnd_str), row, col, rnd_str)
		if i ~= skip_name_row then
			put_top5_text(20, row, col, e.name)
		end
	end
end

local kScrollStartPx = 236.0
local kScrollSpeedPxPerSec = 2.0 / kSimStepSec
local kPreScrollHoldSec = 33.0 * kSimStepSec
local kRowHighlightSec = 75.0 * kSimStepSec
local kRow0InitialElapsedSec = 1.0 * kSimStepSec
local kPostHighlightHoldSec = 62.0 * kSimStepSec
local kPostScrollHoldSec = 73.0 * kSimStepSec

-- Returns done, the new hold_rem and the new dt.
local function advance_hold(hold_rem, dt)
	if dt + kTimeEpsilon >= hold_rem then
		return true, 0.0, max(0.0, dt - hold_rem)
	end
	return false, hold_rem - dt, 0.0
end

-- Returns done, the new val and the new dt.
local function advance_toward(val, target, speed, dt)
	local dist = target - val
	local abs_dist = abs(dist)
	if abs_dist <= kTimeEpsilon then
		return true, target, dt
	end
	local step = speed * dt
	if step + 1e-12 >= abs_dist then
		local used = abs_dist / speed
		return true, target, max(0.0, dt - used)
	end
	return false, val + (dist > 0.0 and step or -step), 0.0
end

local Top5Scene = {}
Top5Scene.__index = Top5Scene
M.Top5Scene = Top5Scene

function Top5Scene.new(entries)
	local self = setmetatable({
		entries_ = M.copy_entries(entries or M.default_top5_entries()),
		high_score_ = 20000,
	}, Top5Scene)
	self:reset()
	return self
end

function Top5Scene:name() return "top5" end
function Top5Scene:set_entries(entries) self.entries_ = M.copy_entries(entries) end
function Top5Scene:set_high_score(high_score) self.high_score_ = high_score end
function Top5Scene:is_finished() return self.finished_ end
function Top5Scene:drain_sfx(out) end

function Top5Scene:reset()
	self.phase_ = "pre_scroll_hold"
	self.scroll_offset_px_ = kScrollStartPx
	self.hold_rem_sec_ = kPreScrollHoldSec
	self.active_row_ = 0
	self.row_elapsed_sec_ = kRow0InitialElapsedSec
	self.finished_ = false
end

function Top5Scene:advance(dt_sec)
	if dt_sec <= 0.0 or self.finished_ then
		return max(0.0, dt_sec)
	end
	local dt = dt_sec
	local done
	while dt > kTimeEpsilon and not self.finished_ do
		local p = self.phase_
		if p == "pre_scroll_hold" then
			done, self.hold_rem_sec_, dt = advance_hold(self.hold_rem_sec_, dt)
			if done then
				self.scroll_offset_px_ = kScrollStartPx
				self.phase_ = "scroll_in"
			end
		elseif p == "scroll_in" then
			done, self.scroll_offset_px_, dt = advance_toward(self.scroll_offset_px_, 0.0, kScrollSpeedPxPerSec, dt)
			if done then
				self.phase_ = "highlight_rows"
				self.active_row_ = 0
				self.row_elapsed_sec_ = kRow0InitialElapsedSec
			end
		elseif p == "highlight_rows" then
			done, self.row_elapsed_sec_, dt = advance_toward(self.row_elapsed_sec_, kRowHighlightSec, 1.0, dt)
			if done then
				self.active_row_ = self.active_row_ + 1
				if self.active_row_ >= #self.entries_ then
					self.phase_ = "post_highlight_hold"
					self.hold_rem_sec_ = kPostHighlightHoldSec
				else
					self.row_elapsed_sec_ = 0.0
				end
			end
		elseif p == "post_highlight_hold" then
			done, self.hold_rem_sec_, dt = advance_hold(self.hold_rem_sec_, dt)
			if done then
				self.scroll_offset_px_ = 0.0
				self.phase_ = "scroll_out"
			end
		elseif p == "scroll_out" then
			done, self.scroll_offset_px_, dt = advance_toward(self.scroll_offset_px_, kScrollStartPx, kScrollSpeedPxPerSec, dt)
			if done then
				self.phase_ = "post_scroll_hold"
				self.hold_rem_sec_ = kPostScrollHoldSec
			end
		elseif p == "post_scroll_hold" then
			done, self.hold_rem_sec_, dt = advance_hold(self.hold_rem_sec_, dt)
			if done then
				self.finished_ = true
				return dt
			end
		end
	end
	return 0.0
end

function Top5Scene:entry_color(idx)
	local p = self.phase_
	if p == "pre_scroll_hold" or p == "scroll_in" then
		return c.kIceWhite
	end
	if p ~= "highlight_rows" then
		return c.kYellow
	end
	if idx < self.active_row_ then
		return c.kYellow
	end
	if idx > self.active_row_ then
		return c.kIceWhite
	end
	local k = floor(self.row_elapsed_sec_ / kSimStepSec + 1e-6)
	if k < 9 then
		return c.kIceWhite
	end
	local m = (k - 9) % 16
	if m < 7 and m % 2 == 0 then
		return c.kGreen
	end
	return c.kBlue
end

function Top5Scene:collect_draw_commands(out)
	dc.clear(out)
	local hud = hud_lib.hud_state()
	hud.high_score = self.high_score_
	hud.round_number = 1
	hud_lib.emit_hud(out, hud)
	if self.phase_ == "pre_scroll_hold" or self.phase_ == "post_scroll_hold" then
		return
	end
	local colors_by_row = {}
	for i = 0, 4 do
		colors_by_row[i + 1] = self:entry_color(i)
	end
	M.emit_top5_board(out, self.entries_, self.scroll_offset_px_, colors_by_row)
end

return M
