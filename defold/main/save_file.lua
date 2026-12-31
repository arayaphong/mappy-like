-- The player's data on this device (mappy/app/progress.lua). It stays when the game is closed.
-- The game goes on without it when the device refuses to read or write.
local M = {}

local function path() return sys.get_save_file("mappy-like", "progress") end

function M.load()
	local ok, data = pcall(function() return sys.load(path()) end)
	if not ok then
		print("save_file: cannot read, starting fresh: " .. tostring(data))
		return nil
	end
	return data
end

function M.save(data)
	local ok, saved = pcall(function() return sys.save(path(), data) end)
	if not ok or not saved then print("save_file: cannot write: " .. tostring(saved)) end
end

return M
