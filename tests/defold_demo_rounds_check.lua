-- D086: the first room after each attract cycle is a fresh draw.
package.path = "defold/?.lua;" .. package.path
local DemoRounds = require "mappy.scenes.demo_rounds"
local house = { "A", "A", false, "B", "B", "B", false, "C", "C", "C", false, "D", "D", "D", false, "A" }

local random, randomseed = math.random, math.randomseed
math.random = function() error("demo consumed a gameplay random choice") end
math.randomseed = function() error("demo reseeded the gameplay stream") end

local first, sides = {}, {}
local function check(seed)
	local full, skipped = DemoRounds.new(seed), DemoRounds.new(seed)
	local previous
	for cycle = 1, 2 do
		local seen = {}
		for group = 1, 3 do
			local visited = {}
			for slot = 1, 4 do
				local round = full:next_round()
				local name = assert(house[round], "bonus or invalid round")
				assert(not seen[round], "round repeated in a bag")
				assert(not visited[name], "house repeated in a group")
				assert(name ~= previous, "same house across a group or bag boundary")
				if not previous then first[round] = true end
				seen[round], visited[name], previous = true, true, name

				-- Visits can end after wildly different numbers of cat decisions.
				assert(skipped:next_round() == round, "cats changed the shuffle")
				for i = 1, 8 do
					local side = full:cat_side()
					assert(side == -1 or side == 1)
					assert(skipped:cat_side() == side, "previous visit changed the cats")
					sides[side] = true
				end
				for i = 1, round do full:cat_side() end
			end
		end
	end
end

check()
check(-1)
check(2147483647)
for seed = 0, 127 do check(seed) end
for round, name in ipairs(house) do
	if name then assert(first[round], "never starts on round " .. round) end
end
assert(sides[-1] and sides[1])
math.random, math.randomseed = random, randomseed
print("ok: 24 draws per seed, all 12 starts, no repeated houses, independent cat and gameplay choices")
