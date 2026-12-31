-- What the player keeps between games: the name, the rounds passed and the best score of each
-- round. Plain data, so the window can hand it to its save file as it is (docs/world-map-plan.md).
local numeric = require "mappy.support.numeric"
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
	local self = setmetatable({ name_ = nil, cleared_ = 0, best_ = {} }, Progress)
	if type(saved.name) == "string" and saved.name:match("^[A-Z.][A-Z.][A-Z.]$") then self.name_ = saved.name end
	-- Rounds without a player are of no use: the name comes first.
	if self.name_ then self.cleared_ = whole(saved.cleared, 0, Progress.kRounds) end
	local best = self.name_ and type(saved.best) == "table" and saved.best or {}
	for round = 1, Progress.kRounds do
		self.best_[round] = round <= self:last_open() and whole(best[round], 0, kMaxScore) or 0
	end
	return self
end

function Progress:data()
	local best = {}
	for round = 1, Progress.kRounds do best[round] = self.best_[round] end
	return { version = Progress.kVersion, name = self.name_, cleared = self.cleared_, best = best }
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

-- RESET: a new player.
function Progress:clear()
	self.name_, self.cleared_ = nil, 0
	for round = 1, Progress.kRounds do self.best_[round] = 0 end
end

return Progress
