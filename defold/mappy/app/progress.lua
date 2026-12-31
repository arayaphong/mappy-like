-- What the player keeps between games: the name and the rounds passed. Plain data, so the
-- window can hand it to its save file as it is (docs/world-map-plan.md).
local numeric = require "mappy.support.numeric"
local max, min = math.max, math.min

local Progress = {}
Progress.__index = Progress

Progress.kVersion = 1
Progress.kRounds = 16 -- The four mansions once each. There is no round after them.

-- saved: what data() returned earlier. A missing or damaged part starts fresh.
function Progress.new(saved)
	if type(saved) ~= "table" or saved.version ~= Progress.kVersion then saved = {} end
	local self = setmetatable({ name_ = nil, cleared_ = 0 }, Progress)
	if type(saved.name) == "string" and saved.name:match("^[A-Z.][A-Z.][A-Z.]$") then self.name_ = saved.name end
	local cleared = saved.cleared
	-- Rounds without a player are of no use: the name comes first.
	if self.name_ and type(cleared) == "number" and cleared == cleared then
		self.cleared_ = numeric.clamp(math.floor(cleared), 0, Progress.kRounds)
	end
	return self
end

function Progress:data()
	return { version = Progress.kVersion, name = self.name_, cleared = self.cleared_ }
end

function Progress:name() return self.name_ end
function Progress:set_name(name) self.name_ = name end
function Progress:cleared() return self.cleared_ end
function Progress:all_cleared() return self.cleared_ >= Progress.kRounds end
-- The last round the player may enter.
function Progress:last_open() return min(self.cleared_ + 1, Progress.kRounds) end
function Progress:pass(round) self.cleared_ = max(self.cleared_, min(round, Progress.kRounds)) end

-- RESET: a new player.
function Progress:clear() self.name_, self.cleared_ = nil, 0 end

return Progress
