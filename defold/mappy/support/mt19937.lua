-- 32-bit Mersenne Twister with the seeding and output of C++ std::mt19937, so a game started with
-- the same seed makes the same random picks as reimpl/ (the intent baselines depend on it).
-- Values are unsigned integers in [0, 2^32) held in Lua numbers.

local bit = require "bit"
local band, bor, bxor = bit.band, bit.bor, bit.bxor
local lshift, rshift = bit.lshift, bit.rshift

local N = 624
local M_OFFSET = 397
local TWO32 = 4294967296
local MATRIX_A = 0x9908B0DF
local UPPER = 0x80000000
local LOWER = 0x7FFFFFFF

-- (a * b) mod 2^32 without losing bits: split a into 16-bit halves so every product stays below 2^53.
local floor = math.floor

local function mul32(a, b)
	local ah = floor(a / 65536)
	local al = a - ah * 65536
	return ((ah * b) % 65536 * 65536 + al * b) % TWO32
end

local function to_u32(x)
	return x % TWO32
end

local Mt19937 = {}
Mt19937.__index = Mt19937

function Mt19937.new(seed)
	local self = setmetatable({ mt = {}, index = N }, Mt19937)
	self:seed(seed or 5489)
	return self
end

function Mt19937:seed(seed)
	local mt = self.mt
	mt[0] = to_u32(seed)
	for i = 1, N - 1 do
		local prev = mt[i - 1]
		local x = to_u32(bxor(prev, rshift(prev, 30)))
		mt[i] = (mul32(1812433253, x) + i) % TWO32
	end
	self.index = N
end

local function twist(mt)
	for i = 0, N - 1 do
		local y = bor(band(mt[i], UPPER), band(mt[(i + 1) % N], LOWER))
		local v = bxor(mt[(i + M_OFFSET) % N], rshift(y, 1))
		if band(y, 1) ~= 0 then
			v = bxor(v, MATRIX_A)
		end
		mt[i] = to_u32(v)
	end
end

-- The next value, as std::mt19937::operator().
function Mt19937:next()
	if self.index >= N then
		twist(self.mt)
		self.index = 0
	end
	local y = self.mt[self.index]
	self.index = self.index + 1
	y = bxor(y, rshift(y, 11))
	y = bxor(y, band(lshift(y, 7), 0x9D2C5680))
	y = bxor(y, band(lshift(y, 15), 0xEFC60000))
	y = bxor(y, rshift(y, 18))
	return to_u32(y)
end

return Mt19937
