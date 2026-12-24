-- Defold owns input. On Linux use SDL2 only for the motors of connected gamepads.
local M = {}
local Driver = {}
Driver.__index = Driver
local SDL_INIT_JOYSTICK = 0x200

local function load_sdl()
	local ffi = package.preload.ffi("ffi")
	ffi.cdef[[
		typedef struct _SDL_Joystick SDL_Joystick;
		int SDL_SetHint(const char *name, const char *value);
		int SDL_InitSubSystem(uint32_t flags);
		void SDL_QuitSubSystem(uint32_t flags);
		const char *SDL_GetError(void);
		int SDL_JoystickEventState(int state);
		void SDL_JoystickUpdate(void);
		int SDL_NumJoysticks(void);
		uint16_t SDL_JoystickGetDeviceVendor(int index);
		uint16_t SDL_JoystickGetDeviceProduct(int index);
		SDL_Joystick *SDL_JoystickOpen(int index);
		int SDL_JoystickHasRumble(SDL_Joystick *pad);
		int SDL_JoystickRumble(SDL_Joystick *pad, uint16_t low, uint16_t high, uint32_t ms);
		void SDL_JoystickClose(SDL_Joystick *pad);
	]]
	local sdl = ffi.load("libSDL2-2.0.so.0")
	-- Resolve the newest required symbol here, before starting an older runtime.
	local has_rumble = sdl.SDL_JoystickHasRumble
	return sdl, ffi, has_rumble
end

function M.new()
	if sys.get_sys_info({ ignore_secure = true }).system_name ~= "Linux" then return end
	local ok, sdl, ffi, has_rumble = pcall(load_sdl)
	if not ok then
		print("gamepad rumble unavailable: " .. tostring(sdl))
		return
	end
	-- Defold does not consume the quit events SDL would turn SIGINT and SIGTERM into.
	if sdl.SDL_SetHint("SDL_NO_SIGNAL_HANDLERS", "1") == 0 then
		print("gamepad rumble unavailable: cannot leave signal handling to Defold")
		return
	end
	if sdl.SDL_InitSubSystem(SDL_INIT_JOYSTICK) ~= 0 then
		print("gamepad rumble: " .. ffi.string(sdl.SDL_GetError()))
		return
	end
	sdl.SDL_JoystickEventState(0)
	return setmetatable({ sdl = sdl, ffi = ffi, has_rumble = has_rumble, pads = {} }, Driver)
end

function Driver:connect(index, info)
	local sdl = self.sdl
	if self.pads[index] then self:disconnect(index) end
	sdl.SDL_JoystickUpdate()
	-- SDL and Defold need not enumerate devices in the same order.
	local count = sdl.SDL_NumJoysticks()
	if count < 0 then
		print("gamepad rumble: " .. self.ffi.string(sdl.SDL_GetError()))
		return
	end
	for i = 0, count - 1 do
		if sdl.SDL_JoystickGetDeviceVendor(i) == info.vendor and
				sdl.SDL_JoystickGetDeviceProduct(i) == info.product then
			local pad = sdl.SDL_JoystickOpen(i)
			if pad == nil then
				print("gamepad rumble: " .. self.ffi.string(sdl.SDL_GetError()))
			else
				local used = false
				for _, other in pairs(self.pads) do
					if other == pad then used = true end
				end
				if not used and self.has_rumble(pad) ~= 0 then
					self.pads[index] = pad
					self.active = self.active or index
					return
				end
				sdl.SDL_JoystickClose(pad)
			end
		end
	end
end

local function send(self, low, high, ms)
	local pad = self.pads[self.active]
	if pad and self.sdl.SDL_JoystickRumble(pad, low, high, ms) ~= 0 then
		print("gamepad rumble: " .. self.ffi.string(self.sdl.SDL_GetError()))
	end
end

function Driver:play(spec)
	send(self, spec.low_freq, spec.high_freq, spec.duration_ms)
end

function Driver:update()
	-- SDL expires timed pulses here, even on frames without a simulation step.
	self.sdl.SDL_JoystickUpdate()
end

function Driver:stop()
	send(self, 0, 0, 0)
end

function Driver:select(index)
	if self.active ~= index then
		self:stop()
		self.active = index
	end
end

function Driver:disconnect(index)
	local pad = self.pads[index]
	if self.active == index then self:stop() end
	if pad then self.sdl.SDL_JoystickClose(pad) end
	self.pads[index] = nil
	if self.active == index then self.active = next(self.pads) end
end

function Driver:close()
	for index in pairs(self.pads) do self:disconnect(index) end
	self.sdl.SDL_QuitSubSystem(SDL_INIT_JOYSTICK)
end

return M
