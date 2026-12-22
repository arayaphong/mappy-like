-- Opening the game's data files (assets/data/*.tsv): from disk with io.open by default, or
-- through a reader the host installs, e.g. main/game.script reading the copies bundled into the
-- game (sys.load_resource). The game logic stays free of engine calls this way.
--
-- files.open(path, mode) returns an object with the parts of a Lua file the logic uses
-- (lines(), read("*a"), close()), or nil and a message, like io.open.

local M = {}

local reader = nil -- function(path) -> contents or nil

function M.set_reader(fn)
	reader = fn
end

local StringFile = {}
StringFile.__index = StringFile

-- Like file:lines(): one line at a time without its "\n" (a "\r" stays), the last line even
-- without a final "\n", nothing after a final "\n".
function StringFile:lines()
	local data, pos = self.data, 1
	return function()
		if pos > #data then
			return nil
		end
		local nl = data:find("\n", pos, true)
		local line
		if nl then
			line, pos = data:sub(pos, nl - 1), nl + 1
		else
			line, pos = data:sub(pos), #data + 1
		end
		return line
	end
end

function StringFile:read(what)
	assert(what == "*a" or what == "a", "files: only read(\"*a\") is supported")
	return self.data
end

function StringFile:close()
end

function M.open(path, mode)
	if reader then
		local data = reader(path)
		if data == nil then
			return nil, path .. ": not found"
		end
		return setmetatable({ data = data }, StringFile)
	end
	return io.open(path, mode or "r")
end

return M
