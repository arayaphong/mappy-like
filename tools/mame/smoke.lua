-- Smoke test for the MAME master: run MAPPY_FRAMES frames from cold boot, report
-- the screen, then exit. Run with -autoboot_script tools/mame/smoke.lua.
local frames = tonumber(os.getenv("MAPPY_FRAMES") or "60")
local screen = manager.machine.screens[":screen"]
local seen = 0

local function report()
    local _, width, height = screen:pixels()
    -- frame_number is a method in mame0289 and a property in later documentation.
    local number = screen.frame_number
    if type(number) == "function" then number = screen:frame_number() end
    print(string.format("smoke: %d frames, screen frame_number %d, %dx%d pixels, time %.9f s",
                        seen, number, width, height, manager.machine.time:as_double()))
end

subscription = emu.add_machine_frame_notifier(function ()
    seen = seen + 1
    if seen < frames then return end
    local ok, err = pcall(report)
    if not ok then print("smoke: error: " .. tostring(err)) end
    manager.machine:exit()  -- exit even after an error, so a failed check cannot hang
end)
