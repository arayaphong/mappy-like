-- Port of reimpl/src/core/scene.hpp.
--
-- A scene is a table with the methods of the C++ Scene interface:
--   scene:name(), scene:reset(), scene:advance(dt_sec) -> leftover seconds,
--   scene:is_finished(), scene:collect_draw_commands(out), scene:drain_sfx(out) (optional).
-- SceneSequence keeps current_ 0-based like the C++ index; scenes_ is a Lua array (index + 1).

local dc = require "mappy.core.draw_commands"

local SceneSequence = {}
SceneSequence.__index = SceneSequence

function SceneSequence.new()
	return setmetatable({ scenes_ = {}, current_ = 0 }, SceneSequence)
end

function SceneSequence:add_scene(scene)
	self.scenes_[#self.scenes_ + 1] = scene
end

function SceneSequence:_at(i)
	return self.scenes_[i + 1]
end

function SceneSequence:reset()
	self.current_ = 0
	if #self.scenes_ > 0 then
		self:_at(0):reset()
	end
end

function SceneSequence:skip_to_next_scene()
	if self.current_ + 1 < #self.scenes_ then
		self.current_ = self.current_ + 1
		self:_at(self.current_):reset()
	end
end

function SceneSequence:seek_scene(scene_name)
	for i = 0, #self.scenes_ - 1 do
		if self:_at(i):name() == scene_name then
			self.current_ = i
			self:_at(i):reset()
			return true
		end
	end
	return false
end

function SceneSequence:find_scene(scene_name)
	for i = 0, #self.scenes_ - 1 do
		if self:_at(i):name() == scene_name then
			return self:_at(i)
		end
	end
	return nil
end

function SceneSequence:current_scene()
	if self.current_ < #self.scenes_ then
		return self:_at(self.current_)
	end
	return nil
end

function SceneSequence:advance(dt_sec)
	local n = #self.scenes_
	if dt_sec <= 0.0 or n == 0 then
		return
	end
	local rem = dt_sec
	while self.current_ < n do
		local cur = self:_at(self.current_)
		if cur:is_finished() then
			if self.current_ + 1 < n then
				self.current_ = self.current_ + 1
				self:_at(self.current_):reset()
				goto continue
			end
			break
		end
		rem = cur:advance(rem)
		if cur:is_finished() and self.current_ + 1 < n then
			self.current_ = self.current_ + 1
			self:_at(self.current_):reset()
			if rem <= 1e-12 then
				break
			end
		else
			break
		end
		::continue::
	end
end

function SceneSequence:collect_draw_commands(out)
	dc.clear(out)
	if self.current_ < #self.scenes_ then
		self:_at(self.current_):collect_draw_commands(out)
	end
end

function SceneSequence:drain_sfx(out)
	for i = 0, #self.scenes_ - 1 do
		local scene = self:_at(i)
		if scene.drain_sfx then
			scene:drain_sfx(out)
		end
	end
end

function SceneSequence:is_finished()
	local n = #self.scenes_
	return n == 0 or (self.current_ + 1 >= n and self:_at(self.current_):is_finished())
end

function SceneSequence:current_index()
	return self.current_
end

function SceneSequence:scene_count()
	return #self.scenes_
end

function SceneSequence:current_scene_name()
	if self.current_ < #self.scenes_ then
		return self:_at(self.current_):name()
	end
	return ""
end

return { SceneSequence = SceneSequence }
