-- the attract-mode scenes.

local top5_lib = require "mappy.scenes.top5_scene"
local SpriteTestScene = require "mappy.scenes.sprite_test_scene"
local BootSelfTestScene = require "mappy.scenes.boot_self_test_scene"
local TitleScene = require "mappy.scenes.title_scene"
local StarringScene = require "mappy.scenes.starring_scene"
local HowtoScene = require "mappy.scenes.howto_scene"
local PlayScene = require "mappy.scenes.play_scene"
local M = {}

-- Join path components with one separator.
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
-- for them, so that their steps count from the same start. with_map: the game with the round map keeps
-- no score table, and its demo shows that game.
function M.build_attract_sequence(assets_dir, sequence, with_boot_scenes, demo_seed, with_map)
	if with_boot_scenes then
		local sprite_test = SpriteTestScene.new()
		local ok, err = sprite_test:load(M.join(assets_dir, "data", "boot_sprite_test.tsv"))
		if not ok then
			return false, err .. " (restore assets/data/boot_sprite_test.tsv from Git)"
		end
		sequence:add_scene(sprite_test)
		sequence:add_scene(BootSelfTestScene.new())
	end
	sequence:add_scene(TitleScene.new())
	sequence:add_scene(StarringScene.new())
	sequence:add_scene(HowtoScene.new())
	sequence:add_scene(PlayScene.new_demo(demo_seed, with_map))
	if not with_map then sequence:add_scene(top5_lib.Top5Scene.new()) end
	return true
end

return M
