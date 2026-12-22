-- Port of reimpl/src/app/attract_sequence.hpp / attract_sequence.cpp: the attract-mode scenes.

local top5_lib = require "mappy.scenes.top5_scene"
local SpriteTestScene = require "mappy.scenes.sprite_test_scene"
local BootSelfTestScene = require "mappy.scenes.boot_self_test_scene"
local TitleScene = require "mappy.scenes.title_scene"
local StarringScene = require "mappy.scenes.starring_scene"
local HowtoScene = require "mappy.scenes.howto_scene"
local PlayScene = require "mappy.scenes.play_scene"
local demo_script = require "mappy.scenes.demo_script"
local DemoCatScript = require "mappy.world.demo_cat_script"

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

-- Fills sequence (a SceneSequence). Returns true, or false and the error text.
-- The game opens on the title (defold/divergences.yaml, D001). with_boot_scenes puts the two
-- start-up check scenes of the original before it: only the runs compared with the baseline ask
-- for them, so that their steps count from the same start.
function M.build_attract_sequence(assets_dir, sequence, with_boot_scenes)
	if with_boot_scenes then
		local sprite_test = SpriteTestScene.new()
		local ok, err = sprite_test:load(M.join(assets_dir, "data", "boot_sprite_test.tsv"))
		if not ok then
			return false, err .. " (run `python3 tools/asset-rip.py` first)"
		end
		sequence:add_scene(sprite_test)
		sequence:add_scene(BootSelfTestScene.new())
	end
	sequence:add_scene(TitleScene.new())
	sequence:add_scene(StarringScene.new())
	sequence:add_scene(HowtoScene.new())

	-- The demo is a game on round 1 played by recorded actor decisions.
	local script = demo_script.DemoScript.new()
	local ok_script, script_err = script:load(M.join(assets_dir, "data", "demo_play_inputs.tsv"))
	if not ok_script then
		return false, script_err .. " (run `python3 tools/asset-rip.py` first)"
	end
	local cat_script = DemoCatScript.new()
	local ok_cats, cats_err = cat_script:load(M.join(assets_dir, "data", "demo_cat_decisions.tsv"))
	if not ok_cats then
		return false, cats_err .. " (record it with `tools/cat-choices.py --demo-trace`)"
	end
	local demo_play = PlayScene.new()
	demo_play:start_demo(script, cat_script)
	sequence:add_scene(demo_play)
	sequence:add_scene(top5_lib.Top5Scene.new())
	return true
end

return M
