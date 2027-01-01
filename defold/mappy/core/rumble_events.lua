-- controller rumble events of interactive play.
-- Kept apart from the sound queues, so traces are not affected.

local M = {}

M.TrampolineBounce1 = 0 -- green -> blue
M.TrampolineBounce2 = 1 -- blue -> yellow
M.TrampolineBounce3 = 2 -- yellow -> red (warning)
M.TrampolineBreak = 3 -- red trampoline tears
M.DoorHitMappy = 4 -- a moving door knocks Mappy back
M.PowerBurst = 5 -- the skill that saves a cornered Mappy
M.Adrenaline = 6 -- the skill that runs Mappy away from a cat
M.Count = 7

M.kRumbleLowFreq = 36700
M.kRumbleHighFreq = 45875
M.kRumbleDurationMs = 115

local LABELS = {
	[0] = "เด้งแทรมโปลีน #1 (เขียว)",
	[1] = "เด้งแทรมโปลีน #2 (น้ำเงิน)",
	[2] = "เด้งแทรมโปลีน #3 (เหลือง->แดง!)",
	[3] = "แทรมโปลีนแดงขาด!",
	[4] = "ประตูฟาดใส่ตัว Mappy!",
	[5] = "ระเบิดพลัง!",
	[6] = "อะดรีนาลีน!",
}

function M.spec_for(ev)
	local label = LABELS[ev]
	if label == nil then
		return { low_freq = 0, high_freq = 0, duration_ms = 0, label = "" }
	end
	return { low_freq = M.kRumbleLowFreq, high_freq = M.kRumbleHighFreq,
		duration_ms = M.kRumbleDurationMs, label = label }
end

function M.trampoline_rumble_for_bounce_count(prior_bounce_count)
	if prior_bounce_count <= 0 then
		return M.TrampolineBounce1
	end
	if prior_bounce_count == 1 then
		return M.TrampolineBounce2
	end
	if prior_bounce_count == 2 then
		return M.TrampolineBounce3
	end
	return M.TrampolineBreak
end

local PRIORITY = { [6] = 7, [5] = 6, [4] = 5, [3] = 4, [2] = 3, [1] = 2, [0] = 1 }

function M.priority(ev)
	return PRIORITY[ev] or 0
end

return M
