-- Ending the program when the player asks for it (QUIT in the pause menu, Esc or Back on the title).

local M = {}

-- C's _exit() through LuaJIT, or nil where there is none.
local function process_exit()
	local ok, exit = pcall(function()
		local ffi = package.preload.ffi("ffi")
		ffi.cdef("void _exit(int status);")
		return ffi.C._exit
	end)
	return ok and exit or nil
end

-- On Android the engine's own way out (sys.exit) shuts down piece by piece and then waits for the
-- system to close its window; on the owner's phone the game froze there. The game has nothing to
-- save or finish, so there the process ends at once and Android closes the window itself.
-- mappy.direct_quit = 1 does the same elsewhere (tests).
function M.now()
	local direct = sys.get_sys_info({ ignore_secure = true }).system_name == "Android"
		or sys.get_config_int("mappy.direct_quit", 0) == 1
	local exit = direct and process_exit()
	print("mappy: quit " .. (exit and "at once" or "through the engine"))
	if exit then
		io.stdout:flush()
		exit(0)
	end
	sys.exit(0)
end

return M
