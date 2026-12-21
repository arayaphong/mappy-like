-- Port of reimpl/src/app/attract_sequence.hpp / attract_sequence.cpp: the attract-mode scenes.
-- Scenes not ported yet are stand-ins (mappy.scenes.pending); the data files they will read are
-- already looked for, so a missing file fails the same way as in reimpl/.

local pending = require "mappy.scenes.pending"
local SpriteTestScene = require "mappy.scenes.sprite_test_scene"
local BootSelfTestScene = require "mappy.scenes.boot_self_test_scene"
local TitleScene = require "mappy.scenes.title_scene"
local StarringScene = require "mappy.scenes.starring_scene"

local M = {}

-- std::filesystem::path operator/: one separator between the parts.
function M.join(dir, ...)
	local out = dir
	for _, part in ipairs({ ... }) do
		if out == "" then
			out = part
		elseif out:sub(-1) == "/" then
			out = out .. part
		else
			out = out .. "/" .. part
		end
	end
	return out
end

local function readable(path)
	local f = io.open(path, "r")
	if f then
		f:close()
		return true
	end
	return false
end

-- Fills sequence (a SceneSequence). Returns true, or false and the error text.
function M.build_attract_sequence(assets_dir, sequence)
	local sprite_test = SpriteTestScene.new()
	local ok, err = sprite_test:load(M.join(assets_dir, "data", "boot_sprite_test.tsv"))
	if not ok then
		return false, err .. " (run `python3 tools/asset-rip.py` first)"
	end
	sequence:add_scene(sprite_test)
	sequence:add_scene(BootSelfTestScene.new())
	sequence:add_scene(TitleScene.new())
	sequence:add_scene(StarringScene.new())
	sequence:add_scene(pending.scene("howto"))

	-- The demo is a game on round 1 played by recorded actor decisions.
	local demo_tsv = M.join(assets_dir, "data", "demo_play_inputs.tsv")
	if not readable(demo_tsv) then
		return false, "Failed to open demo play script: " .. demo_tsv .. " (run `python3 tools/asset-rip.py` first)"
	end
	local cat_tsv = M.join(assets_dir, "data", "demo_cat_decisions.tsv")
	if not readable(cat_tsv) then
		return false, "Failed to open demo cat script: " .. cat_tsv ..
			" (record it with `tools/cat-choices.py --demo-trace`)"
	end
	sequence:add_scene(pending.play_scene(true))
	sequence:add_scene(pending.scene("top5"))
	return true
end

return M
