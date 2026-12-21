-- Port of reimpl/src/scenes/top5_scene.hpp / top5_scene.cpp.
-- Phase 1 holds the TOP 5 table helpers the game session needs; Top5Scene itself comes in phase 4
-- (until then mappy.scenes.pending stands in for it).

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

return M
