-- The skills a player has won: which are ready, and the rest after each use
-- (docs/skills-plan.md, D110 in defold/divergences.yaml).
local min = math.min
local Skills = {}
Skills.__index = Skills

Skills.kRestSec = 10.0
-- Won in this order, whichever bonus round is perfect first. The last one
-- is no skill of its own: the other three then work twice before they rest.
Skills.kRewards = { "burst", "adrenaline", "clover", "double" }
Skills.kNames = {
	burst = "POWER BURST", adrenaline = "ADRENALINE", clover = "LUCKY CLOVER", double = "DOUBLE SKILL",
}
Skills.kHints = {
	burst = "BLASTS CATS WHEN CORNERED", adrenaline = "OUTRUNS A CLOSE CAT",
	clover = "TURNS A LANDING CAT BACK", double = "EACH SKILL WORKS TWICE",
}

-- count: how many bonus rounds the player has ever finished perfectly.
function Skills.new(count)
	local self = setmetatable({ slots_ = {}, by_name_ = {}, charges_ = count >= #Skills.kRewards and 2 or 1 }, Skills)
	for i = 1, min(count, #Skills.kRewards - 1) do
		local slot = { name = Skills.kRewards[i] }
		self.slots_[i], self.by_name_[slot.name] = slot, slot
	end
	self:refill()
	return self
end

-- At the start of a round and after a lost life.
function Skills:refill()
	for _, slot in ipairs(self.slots_) do
		slot.charges, slot.rest_sec, slot.back_sec = self.charges_, nil, nil
	end
end

function Skills:max_charges() return self.charges_ end
-- Each slot: name, charges left, rest_sec since the last use while not full, back_sec since it was full again.
function Skills:slots() return self.slots_ end

function Skills:rest_share(slot) return min(1.0, slot.rest_sec / Skills.kRestSec) end

function Skills:is_ready(name)
	local slot = self.by_name_[name]
	return slot ~= nil and slot.charges > 0
end

function Skills:use(name)
	assert(self:is_ready(name), name)
	local slot = self.by_name_[name]
	slot.charges, slot.rest_sec, slot.back_sec = slot.charges - 1, 0.0, nil
end

-- Only while the round moves. The rest counts from the last use, then all charges return.
function Skills:step(dt_sec)
	for _, slot in ipairs(self.slots_) do
		if slot.rest_sec then
			slot.rest_sec = slot.rest_sec + dt_sec
			if slot.rest_sec + 1e-9 >= Skills.kRestSec then
				slot.charges, slot.rest_sec, slot.back_sec = self.charges_, nil, 0.0
			end
		elseif slot.back_sec then
			slot.back_sec = slot.back_sec + dt_sec
		end
	end
end

return Skills
