-- What the player keeps between games: the rounds passed, the perfect bonus rounds, the high
-- score and the TOP 5. Plain data, so the window can hand it to its save file as it is.
local round_difficulty = require "mappy.world.round_difficulty"
local top5_lib = require "mappy.scenes.top5_scene"
local floor, min, max = math.floor, math.min, math.max

local Progress = {}
Progress.__index = Progress

Progress.kVersion = 1
Progress.kRounds = 16 -- The four mansions once each. There is no round after them.

local function whole(v, low, high)
	if type(v) ~= "number" or v ~= v then return low end
	return max(low, min(high, floor(v)))
end

local function read_top5(saved)
	if type(saved) ~= "table" then return nil end
	local entries = top5_lib.default_top5_entries()
	for i, entry in ipairs(entries) do
		local s = saved[i]
		if type(s) ~= "table" or type(s.name) ~= "string" or #s.name > 3 then return nil end
		entry.score, entry.round, entry.name = whole(s.score, 0, 9999990), whole(s.round, 1, 99), s.name
		if i > 1 and entry.score > entries[i - 1].score then return nil end
	end
	return entries
end

-- saved: what data() returned earlier. A missing or damaged part starts fresh.
function Progress.new(saved)
	if type(saved) ~= "table" or saved.version ~= Progress.kVersion then saved = {} end
	local self = setmetatable({ perfect_ = {} }, Progress)
	self.cleared_ = whole(saved.cleared, 0, Progress.kRounds)
	self.high_score_ = whole(saved.high_score, 20000, 9999990)
	self.top5_ = read_top5(saved.top5)
	for _, round in ipairs(type(saved.perfect) == "table" and saved.perfect or {}) do
		if type(round) == "number" and round_difficulty.is_bonus_round(round) and round <= Progress.kRounds then
			self.perfect_[round] = true
		end
	end
	return self
end

function Progress:data()
	local perfect = {}
	for round = 1, Progress.kRounds do
		if self.perfect_[round] then perfect[#perfect + 1] = round end
	end
	return { version = Progress.kVersion, cleared = self.cleared_, perfect = perfect,
		high_score = self.high_score_, top5 = self.top5_ }
end

function Progress:cleared() return self.cleared_ end
function Progress:all_cleared() return self.cleared_ >= Progress.kRounds end
-- The last round the player may enter.
function Progress:last_open() return min(self.cleared_ + 1, Progress.kRounds) end
function Progress:is_perfect(round) return self.perfect_[round] == true end
function Progress:is_empty() return self.cleared_ == 0 and next(self.perfect_) == nil end
function Progress:high_score() return self.high_score_ end
function Progress:top5() return self.top5_ end

function Progress:pass(round) self.cleared_ = max(self.cleared_, min(round, Progress.kRounds)) end
function Progress:set_perfect(round) self.perfect_[round] = true end
function Progress:set_scores(high_score, top5) self.high_score_, self.top5_ = high_score, top5 end

-- NEW GAME: the rounds close again. The high score and the TOP 5 stay.
function Progress:restart() self.cleared_, self.perfect_ = 0, {} end

return Progress
