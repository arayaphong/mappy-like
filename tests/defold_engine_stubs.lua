-- Minimal engine bindings for the standalone allocation and profile checks.
local function noop() end
local function identity(x) return x end
hash = identity
msg = { post = noop, url = identity }
factory = { create = identity }
model = { play_anim = noop }
go = { get = identity, set = noop, set_position = noop }
vmath = { vector3 = noop, vector4 = noop }
buffer = { VALUE_TYPE_FLOAT32 = 1, create = function() return {} end, get_stream = function() return {} end }
resource = { set_buffer = noop }
sound = { play = noop, stop = noop, pause = noop }
window = { set_listener = noop }
sys = { get_sys_info = function() return { system_name = "Android" } end, get_config_int = function() return 1 end }
