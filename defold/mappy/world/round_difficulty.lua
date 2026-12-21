-- Port of reimpl/src/world/round_difficulty.hpp / round_difficulty.cpp.
-- Phase 1 holds is_bonus_round only (the pending play scene needs it); the rest comes in phase 3.

local numeric = require "mappy.support.numeric"

local M = {}

function M.is_bonus_round(round_number)
	return round_number >= 3 and numeric.imod(round_number - 3, 4) == 0
end

return M
