-- Port of reimpl/src/world/round_difficulty.hpp / round_difficulty.cpp.

local constants = require "mappy.core.constants"
local numeric = require "mappy.support.numeric"

local kSimStepSec = constants.kSimStepSec
local idiv, imod, clamp = numeric.idiv, numeric.imod, numeric.clamp

local M = {}

-- {mappy_add, cat_add, stun_steps, hurry1_units, hurry2_units, initial_cats}
local kRoundTiers = {
	{ 32, 0, 180, 20, 17, 3 }, { 32, 16, 162, 15, 17, 3 }, { 48, 56, 162, 17, 13, 4 },
	{ 48, 64, 162, 17, 13, 4 }, { 48, 96, 150, 15, 12, 4 }, { 64, 80, 138, 10, 12, 5 },
	{ 64, 96, 138, 10, 12, 5 }, { 64, 112, 120, 7, 16, 5 }, { 80, 96, 120, 10, 11, 6 },
	{ 80, 112, 120, 10, 11, 6 }, { 80, 128, 102, 7, 12, 6 }, { 96, 128, 102, 7, 11, 7 },
	{ 96, 144, 102, 7, 11, 7 }, { 96, 160, 90, 4, 10, 7 }, { 112, 144, 90, 7, 11, 7 },
	{ 112, 160, 78, 4, 10, 7 }, { 112, 192, 90, 7, 11, 7 }, { 128, 176, 78, 7, 10, 7 },
	{ 128, 176, 60, 4, 10, 7 }, { 128, 192, 78, 7, 10, 7 }, { 128, 176, 60, 4, 10, 7 },
	{ 128, 208, 78, 7, 9, 7 }, { 128, 224, 78, 7, 10, 7 }, { 128, 224, 60, 4, 10, 7 },
}

local kDefaultMeowkySpawns = {
	{ 385.0, 80.0 }, { 193.0, 176.0 }, { 246.0, 144.0 }, { 339.0, 240.0 },
	{ 65.0, 80.0 }, { 257.0, 240.0 }, { 182.0, 112.0 },
}

local function subpixel_speed_px_per_sec(base_subpx, add_subpx)
	return ((base_subpx + add_subpx) / 256.0) / kSimStepSec
end

function M.is_bonus_round(round_number)
	return round_number >= 3 and imod(round_number - 3, 4) == 0
end

function M.bonus_round_index(round_number)
	if not M.is_bonus_round(round_number) then
		return 0
	end
	return idiv(round_number - 3, 4)
end

function M.normal_round_ordinal(round_number)
	if round_number <= 1 then
		return 1
	end
	local bonus_count = 0
	if round_number >= 3 then
		bonus_count = idiv(round_number - 3, 4) + 1
	end
	return math.max(1, round_number - bonus_count)
end

-- meowky_spawns is a 1-based array of 7 {wx, uy, initial_hdir}.
function M.make_round_difficulty(round_number)
	local ord = M.normal_round_ordinal(round_number)
	local t = kRoundTiers[clamp(ord - 1, 0, #kRoundTiers - 1) + 1]
	local mappy_add, cat_add = t[1], t[2]
	local spawns = {}
	for i, s in ipairs(kDefaultMeowkySpawns) do
		spawns[i] = { wx = s[1], uy = s[2], initial_hdir = 0 }
	end
	return {
		mappy_walk_speed_px_per_sec = subpixel_speed_px_per_sec(224, mappy_add),
		mappy_shaft_speed_px_per_sec = subpixel_speed_px_per_sec(480, mappy_add),
		microwave_speed_px_per_sec = subpixel_speed_px_per_sec(288, mappy_add),
		goro_walk_speed_px_per_sec = subpixel_speed_px_per_sec(256, cat_add),
		goro_shaft_speed_px_per_sec = subpixel_speed_px_per_sec(512, cat_add),
		meowky_walk_speed_px_per_sec = subpixel_speed_px_per_sec(224, cat_add),
		meowky_shaft_speed_px_per_sec = subpixel_speed_px_per_sec(480, cat_add),
		meowky_hurry_boost_px_per_sec = (48.0 / 256.0) / kSimStepSec,
		gosenzo_walk_speed_px_per_sec = subpixel_speed_px_per_sec(256 + 32, cat_add),
		gosenzo_shaft_speed_px_per_sec = subpixel_speed_px_per_sec(512 + 32, cat_add),
		stun_and_hide_sec = t[3] * kSimStepSec,
		hurry_first_sec = t[4] * 256.0 * kSimStepSec,
		hurry_second_sec = t[5] * 256.0 * kSimStepSec,
		initial_meowky_count = clamp(t[6], 1, 7),
		meowky_spawns = spawns,
	}
end

return M
