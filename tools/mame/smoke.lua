-- Smoke test for the MAME master: run MAPPY_FRAMES frames from cold boot, report
-- the screen, then exit. Run with -autoboot_script tools/mame/smoke.lua.
local frames = tonumber(os.getenv("MAPPY_FRAMES") or "60")
local screen = manager.machine.screens[":screen"]
local seen = 0

subscription = emu.add_machine_frame_notifier(function ()
    seen = seen + 1
    if seen < frames then return end
    local _, width, height = screen:pixels()
    print(string.format("smoke: %d frames, screen frame_number %d, %dx%d pixels, time %s s",
                        seen, screen.frame_number, width, height,
                        manager.machine.time:as_double()))
    manager.machine:exit()
end)
