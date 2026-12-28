-- The attract sequence owns this bag across visits to the title screen.
local is_bonus_round = require("mappy.world.round_difficulty").is_bonus_round
local floor = math.floor
local DemoRounds = {}
DemoRounds.__index = DemoRounds

-- Park-Miller keeps all products exact in Lua numbers. The demo never
-- draws from or reseeds the player's math.random sequence.
local kModulus = 2147483647
local function advance(state)
	return state * 48271 % kModulus
end

function DemoRounds.new(seed)
	local houses = { {}, {}, {}, {} }
	for round = 1, 16 do
		if not is_bonus_round(round) then
			-- The first house straddles the end of the layout cycle (16, 1, 2).
			local house = houses[1 + floor(round % 16 / 4)]
			house[#house + 1] = round
		end
	end
	local state = floor(seed or 2) % (kModulus - 1) + 1
	return setmetatable({
		houses_ = houses, draw_ = 0, shuffle_state_ = advance(state),
		cat_seed_ = state, cat_state_ = state,
	}, DemoRounds)
end

local function random_index(self, count)
	self.shuffle_state_ = advance(self.shuffle_state_)
	return 1 + floor(self.shuffle_state_ * count / kModulus)
end

local function shuffle(self, list)
	for i = #list, 2, -1 do
		local j = random_index(self, i)
		list[i], list[j] = list[j], list[i]
	end
end

function DemoRounds:next_round()
	local houses = self.houses_
	if self.draw_ == 0 then
		for _, rounds in ipairs(houses) do shuffle(self, rounds) end
	end

	local slot = self.draw_ % #houses + 1
	if slot == 1 then
		shuffle(self, houses)
		if houses[1] == self.last_house_ then
			local j = 1 + random_index(self, #houses - 1)
			houses[1], houses[j] = houses[j], houses[1]
		end
	end

	local house = houses[slot]
	local round = house[1 + floor(self.draw_ / #houses)]
	self.last_house_ = house
	self.draw_ = (self.draw_ + 1) % (#houses * #house)

	-- Advance the round seed once per visit using a separate multiplier.
	-- Cutting a demo short cannot affect later cats or the order of houses.
	self.cat_seed_ = self.cat_seed_ * 16807 % kModulus
	self.cat_state_ = self.cat_seed_
	return round
end

function DemoRounds:cat_side()
	self.cat_state_ = advance(self.cat_state_)
	return self.cat_state_ < kModulus / 2 and -1 or 1
end

return DemoRounds
