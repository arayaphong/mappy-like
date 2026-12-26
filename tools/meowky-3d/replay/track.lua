-- Follow the second regular cat through the wave-clear door hit. Use the
-- game's own draw commands so the two recordings have one shared camera.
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
local first, last = tonumber(arg[4]), tonumber(arg[5])
print(seconds * 1000)
for step=0,last do
    runner.advance(ctx,step)
    ctx.session:drain_sfx({})
    if step >= first then
        dc.clear(picture)
        ctx.session:collect_draw_commands(picture)
        local count = 0
        for _,cmd in ipairs(picture.sprites) do
            if cmd.image == "sprites/meowky" then
                count = count + 1
                if count == 2 then
                    assert((cmd.meowky_act == 4) == (step >= 1710 and step <= 1950))
                    print(round(cmd.rel_x*224), round(cmd.rel_y*288), cmd.meowky_act, cmd.frame_index)
                    break
                end
            end
        end
        assert(count == 2, "missing Meowky at step "..step)
    end
end
