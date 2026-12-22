-- Port of reimpl/src/scenes/sprite_test_scene.hpp / sprite_test_scene.cpp: the opening sprite
-- parade, timed keyframe sprite lists read from assets/data/boot_sprite_test.tsv.

local constants = require "mappy.core.constants"
local files = require "mappy.support.files"
local dc = require "mappy.core.draw_commands"

local kTimeEpsilon = constants.kTimeEpsilon
local kRefW, kRefH = constants.kRefW, constants.kRefH
local max = math.max

local SpriteTestScene = {}
SpriteTestScene.__index = SpriteTestScene

function SpriteTestScene.new()
	local self = setmetatable({ steps_ = {} }, SpriteTestScene)
	self:reset()
	return self
end

function SpriteTestScene:name() return "boot-sprite-test" end

-- A number token as istream >> double / >> int reads a whole word of the file.
local function number(tok)
	return tok and tonumber(tok) or nil
end

-- Returns true, or false and the error text (the C++ messages).
function SpriteTestScene:load(tsv_path)
	local f = files.open(tsv_path, "r")
	if not f then
		return false, "cannot open " .. tsv_path
	end
	local steps = {}
	local line_no = 0
	local expected_sprites = 0
	local function fail(msg)
		f:close()
		return false, tsv_path .. ":" .. line_no .. ": " .. msg
	end
	for raw in f:lines() do
		line_no = line_no + 1
		local line = raw
		local hash = line:find("#", 1, true)
		if hash then
			line = line:sub(1, hash - 1)
		end
		local t = {}
		for tok in line:gmatch("%S+") do
			t[#t + 1] = tok
		end
		local tag = t[1]
		if tag == nil then
			-- blank
		elseif tag == "STEP" then
			if expected_sprites ~= 0 then
				return fail("incomplete previous STEP")
			end
			local hold = number(t[2])
			local count = t[3] and t[3]:match("^%d+$") and tonumber(t[3]) or nil
			if hold == nil or count == nil or hold <= 0.0 then
				return fail("bad STEP header")
			end
			expected_sprites = count
			steps[#steps + 1] = { hold_sec = hold, sprites = {} }
		elseif tag == "SPRITE" then
			if #steps == 0 or expected_sprites == 0 then
				return fail("unexpected SPRITE")
			end
			local rel_x, rel_y = number(t[2]), number(t[3])
			local function int_tok(tok)
				return tok and tok:match("^[+-]?%d+$") and tonumber(tok) or nil
			end
			local frame, fh, fv = int_tok(t[4]), int_tok(t[5]), int_tok(t[6])
			if rel_x == nil or rel_y == nil or frame == nil or fh == nil or fv == nil or frame < 0 then
				return fail("malformed SPRITE")
			end
			local list = steps[#steps].sprites
			list[#list + 1] = { rel_x = rel_x, rel_y = rel_y, frame_index = frame, flip_h = fh ~= 0, flip_v = fv ~= 0 }
			expected_sprites = expected_sprites - 1
		else
			return fail("unknown keyword " .. tag)
		end
	end
	f:close()
	if expected_sprites ~= 0 or #steps == 0 then
		return false, tsv_path .. ": empty or truncated step sequence"
	end
	self.steps_ = steps
	self:reset()
	return true
end

function SpriteTestScene:reset()
	self.elapsed_sec_ = 0.0
	self.step_elapsed_sec_ = 0.0
	self.step_index_ = 0
	self.finished_ = false
	self.active_ = #self.steps_ > 0
end

function SpriteTestScene:advance(dt_sec)
	local steps = self.steps_
	if dt_sec <= 0.0 or not self.active_ or self.finished_ or #steps == 0 then
		return max(0.0, dt_sec)
	end
	self.elapsed_sec_ = self.elapsed_sec_ + dt_sec
	self.step_elapsed_sec_ = self.step_elapsed_sec_ + dt_sec
	while self.step_index_ < #steps and self.step_elapsed_sec_ + kTimeEpsilon >= steps[self.step_index_ + 1].hold_sec do
		self.step_elapsed_sec_ = self.step_elapsed_sec_ - steps[self.step_index_ + 1].hold_sec
		self.step_index_ = self.step_index_ + 1
		if self.step_index_ >= #steps then
			self.active_ = false
			self.finished_ = true
			return max(0.0, self.step_elapsed_sec_)
		end
	end
	return 0.0
end

function SpriteTestScene:is_finished() return self.finished_ end
function SpriteTestScene:is_active() return self.active_ end
function SpriteTestScene:elapsed_seconds() return self.elapsed_sec_ end

local kSpriteRelW = 16.0 / kRefW
local kSpriteRelH = 16.0 / kRefH

function SpriteTestScene:collect_draw_commands(out)
	if not self.active_ or self.step_index_ >= #self.steps_ then
		return
	end
	for _, item in ipairs(self.steps_[self.step_index_ + 1].sprites) do
		local cmd = dc.image_cmd()
		cmd.image = "sprites/mappy"
		cmd.frame_index = item.frame_index
		cmd.frame_w = 16
		cmd.rel_x = item.rel_x
		cmd.rel_y = item.rel_y
		cmd.rel_w = kSpriteRelW
		cmd.rel_h = kSpriteRelH
		cmd.flip_h = item.flip_h
		cmd.flip_v = item.flip_v
		out.sprites[#out.sprites + 1] = cmd
	end
end

function SpriteTestScene:drain_sfx(out) end

return SpriteTestScene
