-- The game's sound commands (drain_sfx) on the sound components of generated/audio.go, as
-- dispatch_audio_event of reimpl/src/main.cpp and SdlAudio do:
--   NAME       plays once (overlapping plays allowed)
--   loop:NAME  loops until stopped, not started again while it loops
--   stop:NAME  stops every voice of NAME
--   stop_all   stops everything and ends a pause
-- sound_url(id) gives the url of a component of the audio game object.

local Audio = {}
Audio.__index = Audio

function Audio.new(sound_url, names)
	local self = setmetatable({}, Audio)
	self.sound_url = sound_url
	self.names = {}
	for _, n in ipairs(names) do self.names[n] = true end
	self.looping = {}
	self.paused = false
	self.missing = {}
	return self
end

function Audio:known(name)
	if self.names[name] then
		return true
	end
	if not self.missing[name] then
		self.missing[name] = true
		print("audio: no sound named " .. name)
	end
	return false
end

function Audio:play(name)
	if self:known(name) then
		sound.play(self.sound_url(name))
	end
end

function Audio:play_loop(name)
	if self:known(name) and not self.looping[name] then
		self.looping[name] = true
		sound.play(self.sound_url(name .. "_loop"))
	end
end

function Audio:stop(name)
	if self.names[name] then
		sound.stop(self.sound_url(name))
		sound.stop(self.sound_url(name .. "_loop"))
		self.looping[name] = nil
	end
end

function Audio:stop_all()
	for name in pairs(self.names) do
		self:stop(name)
	end
	self:set_paused(false)
end

function Audio:set_paused(paused)
	if paused == self.paused then
		return
	end
	self.paused = paused
	for name in pairs(self.names) do
		sound.pause(self.sound_url(name), paused)
		sound.pause(self.sound_url(name .. "_loop"), paused)
	end
end

function Audio:dispatch(cmd)
	if cmd == "stop_all" then
		self:stop_all()
	elseif cmd:sub(1, 5) == "loop:" then
		self:play_loop(cmd:sub(6))
	elseif cmd:sub(1, 5) == "stop:" then
		self:stop(cmd:sub(6))
	elseif cmd ~= "" then
		self:play(cmd)
	end
end

return Audio
