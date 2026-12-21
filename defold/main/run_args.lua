-- Reads the run arguments the wrapper (tools/defold/mappy-headless) writes:
-- one "key<TAB>value" pair per line, file path given by the game.project value mappy.args_file.
-- Values may hold any characters but tab and newline (test pokes carry '=', ';' and ',').

local M = {}

function M.load()
	local path = sys.get_config_string("mappy.args_file", "")
	local args = {}
	if path == "" then
		return args, nil
	end
	local f, err = io.open(path, "r")
	if not f then
		return nil, "cannot open run arguments: " .. tostring(err)
	end
	for line in f:lines() do
		local key, value = line:match("^([^\t]+)\t(.*)$")
		if key then
			args[key] = value
		end
	end
	f:close()
	return args, nil
end

return M
