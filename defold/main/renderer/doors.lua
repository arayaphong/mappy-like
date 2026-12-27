local numeric = require "mappy.support.numeric"
local constants = require "mappy.core.constants"
local lround = numeric.lround
local REF_W, REF_H = constants.kRefW, constants.kRefH

local Doors = {}

-- Reuse one model per visible door, with separate pools for ordinary and power doors.
-- Each model includes the stationary frame. The shader rotates only its leaf and hardware.
function Doors.draw(pools, cmds, fraction)
	local moving = false
	for _, pool in pairs(pools) do pool.used = 0 end
	for _, cmd in ipairs(cmds) do
		local u = cmd.swing
		if cmd.previous_swing then
			moving = true
			u = cmd.previous_swing + (u - cmd.previous_swing) * fraction
		end
		local key = (cmd.is_power or (cmd.power_leaf and u > 2)) and "d" or "b"
		local pool = pools[key]
		pool.used = pool.used + 1
		local item = pool[pool.used]
		if not item then
			local id = factory.create("#door_" .. key)
			item = { id = id, url = msg.url(nil, id, "panel") }
			pool[pool.used] = item
		end
		local dir = cmd.opens_right and 1 or -1
		local x = lround(cmd.rel_x * REF_W) + (dir == 1 and 4 or 20)
		local y = lround(cmd.rel_y * REF_H) + 24
		if x ~= item.x or y ~= item.y then
			go.set_position(vmath.vector3(x, y, 0), item.id)
			item.x, item.y = x, y
		end
		local flash = key == "d" and u == 0 and (cmd.closed_color_idx + 1) or 0
		if u ~= item.u or dir ~= item.dir or flash ~= item.flash then
			local theta = numeric.clamp(u, 0, 3) * math.pi / 6
			go.set(item.url, "swing", vmath.vector4(math.sin(theta), math.cos(theta), dir, flash))
			item.u, item.dir, item.flash = u, dir, flash
		end
	end
	for _, pool in pairs(pools) do
		for i = pool.used + 1, #pool do
			local item = pool[i]
			if item.x then
				go.set_position(vmath.vector3(-100, -100, 0), item.id)
				item.x = nil
			end
		end
	end
	return moving
end

return Doors
