-- Append in delivery order and empty the pending queue without replacing it.
-- A nil destination discards events from an inactive scene.
local M = {}

function M.drain(queue, out)
	for i = 1, #queue do
		if out then out[#out + 1] = queue[i] end
		queue[i] = nil
	end
end

return M
