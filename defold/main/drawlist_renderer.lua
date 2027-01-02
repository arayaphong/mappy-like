-- Coordinate the display passes. Keep all choices about which mesh goes
-- before or after a model here, in the order used by mappy.render_script.
local constants = require "mappy.core.constants"
local Actors = require "main.renderer.actors"
local Batch = require "main.renderer.batch"
local Doors = require "main.renderer.doors"
local Effects = require "main.renderer.effects"
local Sprites = require "main.renderer.sprites"
local Trampolines = require "main.renderer.trampolines"
local UI = require "main.renderer.ui"

-- The render script holds this same table across refreshes.
local shown = { rects = false }
local Renderer = { shown = shown }
Renderer.__index = Renderer
local empty = {}

function Renderer.new(urls)
	local self = setmetatable({}, Renderer)
	self.batches = { main = Batch.new(urls.main), actors = Batch.new(urls.actors),
		neon = Batch.new(urls.neon), overlay = Batch.new(urls.overlay),
		after_player = Batch.new(urls.after_player), after_goro = Batch.new(urls.after_goro),
		after_meowky = Batch.new(urls.after_meowky), after_gosenzo = Batch.new(urls.after_gosenzo) }
	self.player = { url = urls.player }
	self.goro = { url = urls.goro }
	self.meowkies = { used = 0 }
	self.ghosts = { used = 0 }
	self.gosenzo = { url = urls.gosenzo }
	self.door_pools = { b = {}, d = {} }
	self.overlay = { url = urls.rects, count = -1 }
	self.missing = {}
	self.labels = { bg_text = {}, fg_text = {}, overlay_text = {} }
	return self
end

-- A focus change can invalidate all meshes, even if no command changed.
function Renderer:send_again()
	for _, batch in pairs(self.batches) do batch.stale = true end
end

-- The stars stay while the cat blinks.
local function hidden_cat(batch, cmd, offset)
	if cmd.daze_sec then Effects.draw_stars(batch, cmd, offset) end
	return batch
end

-- During M06 the catcher belongs behind the player. The signs and later
-- sprites still go in front. Hidden actors never split a sprite batch.
local function actor(self, batch, cmd, offset)
	local layers = self.batches
	local caught = shown.player and self.player.act == 6
	if cmd.mappy_act then
		Actors.draw_player(self.player, cmd, offset)
		shown.player = true
		batch = layers.after_player
	elseif cmd.goro_act then
		if not Actors.draw_goro(self.goro, cmd, offset) then return hidden_cat(batch, cmd, offset) end
		shown.goro, shown.goro_first = true, not shown.player or caught
		if not caught then batch = layers.after_goro end
		if cmd.daze_sec then Effects.draw_stars(batch, cmd, offset) end
	elseif cmd.meowky_act then
		if not Actors.draw_meowky(self.meowkies, cmd, offset) then return hidden_cat(batch, cmd, offset) end
		shown.meowky, shown.meowky_first = true, caught
		if not caught then batch = layers.after_meowky end
		if cmd.daze_sec then Effects.draw_stars(batch, cmd, offset) end
	else
		Actors.draw_gosenzo(self.gosenzo, cmd, offset)
		shown.gosenzo, shown.gosenzo_first = true, caught
		if not caught then batch = layers.after_gosenzo end
	end
	if cmd.daze_sec and not cmd.daze_still then self.interpolating = true end
	if not cmd.motion_held and cmd.gosenzo_act ~= 3 then self.interpolating = true end
	return batch
end

local catchers = { ["sprites/goro"] = true, ["sprites/meowky"] = true, ["sprites/gosenzo"] = true }

-- Return the current layer so a model in one list also affects the next.
local function images(self, batch, cmds, offset)
	local layers = self.batches
	for _, cmd in ipairs(cmds or empty) do
		if cmd.roof_hidden then
			-- Waiting for release or still above the roof.
		elseif cmd.mappy_act or cmd.goro_act or cmd.meowky_act or cmd.gosenzo_act then
			if cmd.charm_sec then
				if not Effects.is_blinked_out(cmd, offset) then batch = actor(self, batch, cmd, offset) end
				Effects.draw_charm_sparks(batch, cmd, offset)
				if not cmd.charm_held then self.interpolating = true end
			else
				batch = actor(self, batch, cmd, offset)
			end
		elseif cmd.goro_sign then
			-- The G06 model already carries this placard.
		elseif cmd.image == "fx/burst" then
			if Effects.draw_burst(batch, cmd, offset) then self.interpolating = true end
		elseif cmd.image == "fx/clover" then
			if Effects.draw_clover(batch, cmd, offset) then self.interpolating = true end
		elseif cmd.image == "fx/run" then
			if Effects.draw_run(batch, cmd, offset) then self.interpolating = true end
			shown.ghosts = Actors.draw_ghosts(self.ghosts, cmd, offset)
		elseif cmd.image == "ui/mappy_logo" then
			shown.neon = cmd.curtain and "front" or "back"
			Sprites.neon(layers.neon, cmd)
		else
			local target = batch
			if batch == layers.after_player and self.player.act == 6 and catchers[cmd.image] then
				target = shown.meowky and layers.after_meowky or shown.goro and layers.after_goro or layers.actors
			end
			if Sprites.draw(target, cmd, offset, self.missing) then self.interpolating = true end
		end
	end
	return batch
end

function Renderer:frame(draw, fraction)
	fraction = fraction or 1
	local offset = (fraction - 1) * constants.kSimStepSec
	local layers = self.batches
	for _, batch in pairs(layers) do batch.count = 0 end
	shown.neon = nil
	shown.player = false
	shown.goro, shown.goro_first = false, false
	shown.meowky, shown.meowky_first = false, false
	shown.gosenzo, shown.gosenzo_first = false, false
	shown.ghosts = false
	local cats, ghosts = self.meowkies.used, self.ghosts.used
	self.meowkies.used, self.ghosts.used = 0, 0
	self.interpolating = false

	local background = images(self, layers.main, draw.bg_images, offset)
	if Doors.draw(self.door_pools, draw.bg_doors or empty, fraction) then self.interpolating = true end
	if Trampolines.draw(background, draw.bg_trampolines or empty, fraction) then self.interpolating = true end
	UI.texts(self.labels, "bg_text", background, draw.bg_texts or empty)

	local layer = images(self, layers.actors, draw.hud_images, offset)
	Effects.draw_charm_glows(layer, draw.sprites or empty, offset)
	layer = images(self, layer, draw.sprites, offset)
	layer = images(self, layer, draw.fg_images, offset)
	UI.texts(self.labels, "fg_text", layer, draw.fg_texts or empty)
	shown.rects = UI.rects(self.overlay, draw.overlay_rects or empty)
	layer = images(self, layers.overlay, draw.overlay_images, offset)
	UI.texts(self.labels, "overlay_text", layer, draw.overlay_texts or empty)

	Actors.retire(self.meowkies, cats)
	Actors.retire(self.ghosts, ghosts)
	Batch.upload_all(layers)
end

return Renderer
