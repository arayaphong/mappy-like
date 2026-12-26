-- Follow Mappy, the first cat on foot or the second through the door hit.
-- Both recordings share the camera from the game's draw commands.
package.path = "defold/?.lua;" .. package.path
local runner = require "mappy.app.headless_runner"
local dc = require "mappy.core.draw_commands"
local round = require("mappy.support.numeric").lround
local seconds = require("mappy.core.constants").kSimStepSec
local ctx = assert(runner.open_session({
    assets="assets", boot_scenes=true, input=arg[1], cat_choices=arg[2], poke=arg[3]
}, 1))
assert(runner.start_session(ctx))
local picture = dc.reusable_draw_list()
local first, last, target = tonumber(arg[4]), tonumber(arg[5]), tonumber(arg[6])
local player = arg[6] == "mappy"
assert(player or target, "missing replay target")
print(seconds * 1000)
for step=0,last do
    runner.advance(ctx,step)
    ctx.session:drain_sfx({})
    if step >= first then
        dc.clear(picture)
        ctx.session:collect_draw_commands(picture)
        local count = 0
        for _,cmd in ipairs(picture.sprites) do
            if player and cmd.mappy_act then
                assert((cmd.mappy_act == 6) == (step >= 2391), "unexpected M06 timing")
                print(round(cmd.rel_x*224), round(cmd.rel_y*288), cmd.mappy_act, round(cmd.motion_sec/seconds))
                count = 1
                break
            elseif not player and cmd.image == "sprites/meowky" then
                count = count + 1
                if count == target then
                    if target == 1 then
                        assert((cmd.meowky_act == 1) == (step >= 1766 and step < 1884))
                    else
                        assert((cmd.meowky_act == 4) == (step >= 1710 and step <= 1950))
                    end
                    print(round(cmd.rel_x*224), round(cmd.rel_y*288), cmd.meowky_act, cmd.frame_index)
                    break
                end
            end
        end
        assert(count == (player and 1 or target), "missing replay target at step "..step)
    end
end
