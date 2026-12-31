-- What the player keeps between games: the name, the rounds passed, the best score of each
-- round, the perfect bonus rounds and the extra lives they gave. Plain data, so the window can hand it to its save file as it is (docs/world-map-plan.md).
local numeric = require "mappy.support.numeric"
local is_bonus_round = require("mappy.world.round_difficulty").is_bonus_round
local max, min = math.max, math.min

local Progress = {}
Progress.__index = Progress

Progress.kVersion = 1
Progress.kRounds = 16 -- The four mansions once each. There is no round after them.
-- The best scores of all rounds together decide the lives in reserve at the start.
local kLivesByTotal = { { 100000, 5 }, { 50000, 4 }, { 20000, 3 }, { 0, 2 } }
local kMaxScore = 9999990

local function whole(v, low, high)
	if type(v) ~= "number" or v ~= v then return low end
	return numeric.clamp(math.floor(v), low, high)
end

-- saved: what data() returned earlier. A missing or damaged part starts fresh.
function Progress.new(saved)
	if type(saved) ~= "table" or saved.version ~= Progress.kVersion then saved = {} end
	local self = setmetatable({ name_ = nil, cleared_ = 0, best_ = {}, perfect_ = {}, extra_lives_ = 0 }, Progress)
	if type(saved.name) == "string" and saved.name:match("^[A-Z.][A-Z.][A-Z.]$") then self.name_ = saved.name end
	-- Rounds without a player are of no use: the name comes first.
	if self.name_ then self.cleared_ = whole(saved.cleared, 0, Progress.kRounds) end
	local best = self.name_ and type(saved.best) == "table" and saved.best or {}
	for round = 1, Progress.kRounds do
		self.best_[round] = round <= self:last_open() and whole(best[round], 0, kMaxScore) or 0
	end
	local perfect, perfects = self.name_ and type(saved.perfect) == "table" and saved.perfect or {}, 0
	for _, round in ipairs(perfect) do
		if type(round) == "number" and round >= 1 and round <= self:last_open() and is_bonus_round(round)
			and not self.perfect_[round] then
			self.perfect_[round], perfects = true, perfects + 1
		end
	end
	self.extra_lives_ = whole(saved.extra_lives, 0, perfects)
	return self
end

function Progress:data()
	local best, perfect = {}, {}
	for round = 1, Progress.kRounds do
		best[round] = self.best_[round]
		if self.perfect_[round] then perfect[#perfect + 1] = round end
	end
	return { version = Progress.kVersion, name = self.name_, cleared = self.cleared_, best = best,
		perfect = perfect, extra_lives = self.extra_lives_ }
end

function Progress:name() return self.name_ end
function Progress:set_name(name) self.name_ = name end
function Progress:cleared() return self.cleared_ end
function Progress:all_cleared() return self.cleared_ >= Progress.kRounds end
-- The last round the player may enter.
function Progress:last_open() return min(self.cleared_ + 1, Progress.kRounds) end
function Progress:pass(round) self.cleared_ = max(self.cleared_, min(round, Progress.kRounds)) end

function Progress:best_score(round) return self.best_[round] end
-- Keeps score if it beats the round's best. Returns whether it did.
function Progress:record(round, score)
	if score <= self.best_[round] then return false end
	self.best_[round] = min(score, kMaxScore)
	return true
end

function Progress:total_score()
	local total = 0
	for round = 1, Progress.kRounds do total = total + self.best_[round] end
	return total
end

function Progress:start_lives()
	local total = self:total_score()
	for _, rule in ipairs(kLivesByTotal) do
		if total >= rule[1] then return rule[2] end
	end
end

function Progress:is_perfect(round) return self.perfect_[round] == true end
function Progress:extra_lives() return self.extra_lives_ end

-- The first perfect game of each bonus round gives an extra life, also after that one is used.
function Progress:win_extra_life(round)
	if self.perfect_[round] then return end
	self.perfect_[round], self.extra_lives_ = true, self.extra_lives_ + 1
end

function Progress:use_extra_life() self.extra_lives_ = max(0, self.extra_lives_ - 1) end

-- RESET: a new player.
function Progress:clear()
	self.perfect_, self.extra_lives_ = {}, 0
	self.name_, self.cleared_ = nil, 0
	for round = 1, Progress.kRounds do self.best_[round] = 0 end
end

return Progress
