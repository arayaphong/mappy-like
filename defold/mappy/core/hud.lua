-- the score line at the top, the lives / CREDIT line
-- and the round flags at the bottom, and the one way points are added.

local dc = require "mappy.core.draw_commands"
local constants = require "mappy.core.constants"
local numeric = require "mappy.support.numeric"

local colors = constants.colors
local kGridCols, kGridRows = constants.kGridCols, constants.kGridRows
local kRefW, kRefH = constants.kRefW, constants.kRefH
local idiv, imod, clamp = numeric.idiv, numeric.imod, numeric.clamp
local format = string.format

local M = {}

-- Bonus lives at 20000 and 70000; none after that.
local kBonusLifeScores = { 20000, 70000 }

-- HudState.
function M.hud_state()
	return {
		score_1up = 0,
		high_score = 20000,
		round_number = 0,
		reserve_lives = 0,
		show_lives = false,
		-- Without the lives, the CREDIT line is drawn in their place unless this is off (name entry).
		show_credit_line = true,
		show_1up_label = true,
		score_enabled = true,
		-- How many of the bonus-life scores have been reached.
		bonus_lives_given = 0,
	}
end

function M.copy_hud_state(h)
	return {
		score_1up = h.score_1up,
		high_score = h.high_score,
		round_number = h.round_number,
		reserve_lives = h.reserve_lives,
		show_lives = h.show_lives,
		show_credit_line = h.show_credit_line,
		show_1up_label = h.show_1up_label,
		score_enabled = h.score_enabled,
		bonus_lives_given = h.bonus_lives_given,
		skills = h.skills,
	}
end

-- Adds points while scoring is on; the high score follows; reaching the next bonus-life score
-- gives a life. Returns true when a life was given.
function M.add_score(hud, points)
	if not hud.score_enabled or points <= 0 then
		return false
	end
	hud.score_1up = hud.score_1up + points
	if hud.score_1up > hud.high_score then
		hud.high_score = hud.score_1up
	end
	local given = math.max(0, hud.bonus_lives_given)
	if given < #kBonusLifeScores and hud.score_1up >= kBonusLifeScores[given + 1] then
		hud.bonus_lives_given = hud.bonus_lives_given + 1
		hud.reserve_lives = hud.reserve_lives + 1
		return true
	end
	return false
end

function M.bonus_life_line_count()
	return #kBonusLifeScores
end

local kOrdinals = { "1ST", "2ND" }

-- "1ST BONUS FOR  20000 PTS.": the hundred-thousands digit is '1' or blank.
function M.bonus_life_line(index)
	if index < 0 or index >= M.bonus_life_line_count() then
		return ""
	end
	local thousands = idiv(kBonusLifeScores[index + 1], 1000)
	local text = kOrdinals[index + 1] .. " BONUS FOR "
	text = text .. ((thousands >= 100) and "1" or " ")
	text = text .. string.char(48 + imod(idiv(thousands, 10), 10))
	text = text .. string.char(48 + imod(thousands, 10))
	text = text .. "000 PTS."
	return text
end

function M.put_grid_text(dst, col, row, color, text)
	dst[#dst + 1] = dc.text_cmd(text, col / kGridCols, row / kGridRows, color, dst)
end

function M.put_stage_text(dst, col, row, color, text)
	dst[#dst + 1] = dc.text_cmd(text, (col + constants.kStageTextOffsetCells) / kGridCols, row / kGridRows, color, dst)
end

-- "PLAYER 1  READY!", or the name of the player at the same middle.
function M.put_ready_text(out, layer, col, row)
	local name = out.player_name
	M.put_stage_text(layer, name and col + 3 or col, row, colors.kGreen, name and name .. " READY!" or "PLAYER 1  READY!")
end

local function hud_image(out, image, x)
	local cmd = dc.image_cmd(out)
	cmd.image = image
	cmd.rel_x = x / kRefW
	cmd.rel_y = 272.0 / kRefH
	out.hud_images[#out.hud_images + 1] = cmd
end

local function emit_scores(out, hud)
	local best_label = out.best_label or "HIGH SCORE"
	if hud.show_1up_label then
		M.put_grid_text(out.fg_texts, 3, 0, colors.kRed, format("%-6s%s", out.score_name or out.player_name or "1UP", best_label))
	else
		M.put_grid_text(out.fg_texts, 9, 0, colors.kRed, best_label)
	end

	local scores = out.shown_scores or hud
	local shown_score = scores.score_1up
	if out.only_best then
		local hi = scores.high_score == 0 and "00" or format("%d", scores.high_score)
		M.put_grid_text(out.fg_texts, math.max(8, 17 - #hi), 1, colors.kCream, hi)
	elseif shown_score == 0 and scores.high_score == 20000 then
		M.put_grid_text(out.fg_texts, 5, 1, colors.kCream, "00     20000")
	else
		local p1 = (shown_score == 0) and "00" or format("%d", shown_score)
		local hi = scores.high_score == 0 and "00" or format("%d", scores.high_score)
		local p1_col = math.max(0, 7 - #p1)
		local hi_col = math.max(8, 17 - #hi)
		M.put_grid_text(out.fg_texts, p1_col, 1, colors.kCream, p1)
		M.put_grid_text(out.fg_texts, hi_col, 1, colors.kCream, hi)
	end
end

-- out.shown_scores, when set, holds the two scores to show in place of hud's (attract screens).
local kSkillCells = { burst = 0, adrenaline = 1, clover = 2, double = 3 }
function M.skill_cell(name) return kSkillCells[name] end

local kSkillPitch = 17.0
local kSkillBackSec = 0.3

-- One icon of a sheet with the colours above the grey ones; from, to: the rows to show.
local function skill_icon(out, sheet, size, cell, grey, x, y, from, grown)
	local cmd = dc.image_cmd(out)
	cmd.image, cmd.frame_index, cmd.frame_w = sheet, cell, size
	cmd.src_y, cmd.src_h = (grey and size or 0) + from, size - from
	local more = size * (grown - 1)
	cmd.rel_x, cmd.rel_y = (x - more / 2) / kRefW, (y + from - more / 2) / kRefH
	if more > 0 then cmd.rel_w, cmd.rel_h = (size + more) / kRefW, (size + more) / kRefH end
	out.hud_images[#out.hud_images + 1] = cmd
end

-- Grey with the colour rising from the bottom while a skill rests, and a little jump when it is
-- back. With two charges the icons are smaller, over a dot for each charge.
local function emit_skills(out, skills)
	local slots, double = skills:slots(), skills:max_charges() == 2
	local sheet, size = double and "ui/skills_small" or "ui/skills", double and 14 or 16
	for i, slot in ipairs(slots) do
		local center = kRefW - 9.0 - kSkillPitch * (#slots - i)
		local x, cell = center - size / 2, kSkillCells[slot.name]
		if slot.charges > 0 then
			local t = slot.back_sec
			local grown = t and t < kSkillBackSec and 1 + 0.28 * math.sin(math.pi * t / kSkillBackSec) or 1
			skill_icon(out, sheet, size, cell, false, x, 272, 0, grown)
		else
			skill_icon(out, sheet, size, cell, true, x, 272, 0, 1)
			local from = size - math.floor(size * skills:rest_share(slot))
			if from < size then skill_icon(out, sheet, size, cell, false, x, 272, from, 1) end
		end
		for dot = 1, double and 2 or 0 do
			local cmd = dc.image_cmd(out)
			cmd.image, cmd.frame_index, cmd.frame_w = "ui/charges", dot <= slot.charges and 0 or 1, 3
			cmd.rel_x, cmd.rel_y = (center - 8 + 5 * dot - 1) / kRefW, 285 / kRefH
			out.hud_images[#out.hud_images + 1] = cmd
		end
	end
end

-- out.hide_scores leaves the top line out. out.player_name, when set, stands in place of 1UP,
-- and out.best_label in place of HIGH SCORE. out.score_name stands there for a demo, and
-- out.only_best leaves the left value out. out.hide_credit leaves the CREDIT line out,
-- and out.hide_round the round flags.
-- The top line ("1UP   HIGH SCORE" and the values) and the bottom line (CREDIT / lives / round flags).
function M.emit_hud(out, hud)
	hud = hud or M.hud_state()
	if not out.hide_scores then emit_scores(out, hud) end

	if hud.show_lives then
		local badge_count = clamp(hud.reserve_lives, 0, 5)
		for i = 0, badge_count - 1 do
			hud_image(out, "ui/life_badge", i * 16.0)
		end
	elseif hud.show_credit_line and not out.hide_credit then
		M.put_grid_text(out.fg_texts, 2, 35, colors.kYellow, "CREDIT \226\136\158")
	end

	if hud.skills then emit_skills(out, hud.skills) end
	if hud.round_number > 0 and not out.hide_round then
		local right_x = 224.0
		local tens = idiv(hud.round_number, 10)
		for _ = 1, tens do
			if right_x < 16.0 then
				break
			end
			right_x = right_x - 16.0
			hud_image(out, "ui/round_ten", right_x)
		end
		if imod(hud.round_number, 10) >= 5 and right_x >= 16.0 then
			right_x = right_x - 16.0
			hud_image(out, "ui/round_five", right_x)
		end
		local unit_roses = imod(hud.round_number, 5)
		local i = 0
		while i < unit_roses and right_x >= 8.0 do
			right_x = right_x - 8.0
			hud_image(out, "ui/round_rose", right_x)
			i = i + 1
		end
	end
end

return M
