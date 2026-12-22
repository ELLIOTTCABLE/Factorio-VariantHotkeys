-- THROWAWAY SKETCH: two experimental HUDs showing the neighbours of the held item after a hotkey press.
-- Remove this file, its `require` and its one call in control.lua, and the "hud-sketch" settings/locale to remove it entirely.
--
-- Sketch A ("cursor"): item icons drawn in the world around the mouse cursor with LuaRendering.
-- Sketch B ("quickbar"): a small T-shaped GUI placed (approximately) just above the quickbar.
--
-- NOTE: this ignores the "skip unresearched items" filtering entirely; it walks the unfiltered transition table.

local HudSketch = {}

------------------------------------------------------------------------
-- Tweakable constants.
------------------------------------------------------------------------

-- How many neighbours to show in each direction.
local STEPS = { LEFT = 3, RIGHT = 3, UP = 3, DOWN = 2 }

-- Sketch A (cursor). All distances and sizes are in tiles, the same for every kind of item, so the cross doesn't change size while cycling.
local CURSOR = {
	first_offset = 1.8, -- Distance from the centre to the nearest neighbour's centre. Leaves half an icon of breathing room around the held ghost.
	step = 1.1, -- Distance between successive neighbours.
	icon_size = 1.0, -- Width/height of the nearest icon.
	scale = { 1.0, 0.8, 0.65 }, -- Size multiplier per step (1 = nearest).
	alpha = { 0.9, 0.6, 0.4 }, -- Icon opacity per step.
	-- Background: one faint dark disc behind everything, with a clear hole in the middle for the held ghost, strongest just outside the hole and fading to nothing at the rim.
	disc_sprite = "VariantHotkeys-hud-sketch-disc", -- graphics/hud-sketch-disc.png: the image spans 9 tiles; hole 1.5 tiles across; rim at 4.5 tiles from the centre.
	disc_size = 9, -- Drawn width/height in tiles. Change this to scale the whole disc (the hole scales with it).
	disc_alpha = 1.0, -- Multiplier on the image's own opacity (which peaks at 0.6 just outside the hole).
	far_north = 100000, -- For buildings: how far north (tiles) the fixed point the sprites face is. This is what stops the cross turning when the building is rotated.
	render_layer = "226", -- Icons: the "cursor" layer, the highest named one.
	disc_render_layer = "225", -- Disc: one layer below, so it can never be drawn over an icon (within one layer the game picks the order itself).
	-- For items that aren't placed in the world, the game draws the held icon with its top-left corner at the mouse pointer, and mods can't ask where. Measured from a screenshot, so a GUESS.
	item_centre_px = { 16, 18 }, -- From the pointer tip to the centre of the held icon (right, down), in pixels.
	pixels_per_tile = 32, -- At zoom 1.
}

-- Sketch B (quickbar). All pixel values are at display scale 1 and get multiplied by player.display_scale.
local QUICKBAR = {
	slot_size = 40, -- Width/height of one quickbar slot (style "slot_button" is size 40).
	bottom_margin = 8, -- GUESS: gap between the bottom of the screen and the bottom quickbar row.
	left_offset = 0, -- GUESS: horizontal shift of the slot block from "perfectly centred on screen". The real bar has the shortcut bar and page buttons beside it, so this is probably not 0.
	half_gap = 4, -- GUESS: the bar seems to be drawn as two tables of half-width with spacing 4 between them (quick_bar_inner_panel horizontal_spacing = 4).
	max_rows = 4, -- Screen rows probed with get_active_quick_bar_page.
	frame_style = "invisible_frame", -- Borderless frame from core style.lua. Try "frame" or "quick_bar_slot_window_frame" for a visible background.
	cell_style = "slot_button",
	centre_style = "yellow_slot_button",
}

local FRAME_NAME = "VariantHotkeys-hud-sketch"

------------------------------------------------------------------------
-- Helpers.
------------------------------------------------------------------------

local function state(playerIndex)
	storage.hud_sketch = storage.hud_sketch or {}
	local s = storage.hud_sketch[playerIndex]
	if s == nil then
		s = { renders = {}, expires = nil }
		storage.hud_sketch[playerIndex] = s
	end
	return s
end

local function validItem(name)
	return name ~= nil and prototypes.item[name] ~= nil and helpers.is_valid_sprite_path("item/" .. name)
end

---@param player LuaPlayer
---@return string|nil
local function heldItemName(player)
	-- Same approach as getPlayerHeldItem in control.lua.
	if player.cursor_stack ~= nil and player.cursor_stack.valid_for_read then
		return player.cursor_stack.name
	elseif player.cursor_ghost ~= nil then
		local name = player.cursor_ghost.name
		if type(name) ~= "string" and name ~= nil then name = name.name end
		return name
	end
end

-- Returns the list of neighbour names in the given direction, nearest first.
local function walk(tables, key, start)
	local result = {}
	local dict = tables and tables[key]
	if dict == nil then return result end
	local current = start
	for _ = 1, STEPS[key] do
		local nextName = dict[current]
		if nextName == nil or nextName == start or not validItem(nextName) then break end
		result[#result + 1] = nextName
		current = nextName
	end
	return result
end

local function clearRenders(s)
	for _, obj in pairs(s.renders or {}) do
		if obj and obj.valid then obj.destroy() end
	end
	s.renders = {}
end

local function clearFrame(player)
	if player and player.valid then
		local frame = player.gui.screen[FRAME_NAME]
		if frame and frame.valid then frame.destroy() end
	end
end

local function clearAll(player, s)
	clearRenders(s)
	clearFrame(player)
	s.expires = nil
end

------------------------------------------------------------------------
-- Sketch A: cursor.
------------------------------------------------------------------------

local DIRECTION_VECTORS = { LEFT = { -1, 0 }, RIGHT = { 1, 0 }, UP = { 0, -1 }, DOWN = { 0, 1 } }

-- Our own estimate of where the game snaps a building of this item to, given the raw cursor position. Only used to keep the cross still; see drawCursor.
local function snappedCentre(proto, pos, direction)
	local w, h = 1, 1
	local entity = proto.place_result
	if entity ~= nil then
		w, h = entity.tile_width or 1, entity.tile_height or 1
		if direction == defines.direction.east or direction == defines.direction.west then w, h = h, w end
	end
	local function snap(v, size)
		if size % 2 == 1 then return math.floor(v) + 0.5 end -- Odd sizes centre on a tile.
		return math.floor(v + 0.5) -- Even sizes centre on a tile corner.
	end
	return { x = snap(pos.x, w), y = snap(pos.y, h) }
end

local function drawCursor(player, s, neighbours, ttl, centreName, event)
	local proto = prototypes.item[centreName]
	local cursor = event and event.cursor_position
	-- Buildings and tiles: centre on the game's grid-snapped build position. Everything else: centre on the held icon beside the mouse pointer.
	local buildable = proto ~= nil and (proto.place_result ~= nil or proto.place_as_tile_result ~= nil) and cursor ~= nil
	local baseX, baseY = 0, 0
	if not buildable then
		local tilesPerPixel = 1 / (CURSOR.pixels_per_tile * (player.zoom or 1))
		baseX = CURSOR.item_centre_px[1] * tilesPerPixel
		baseY = CURSOR.item_centre_px[2] * tilesPerPixel
	end

	-- Keep the cross where it first appeared for as long as the mouse hasn't moved. Otherwise it would shift by half a tile whenever the next item snaps differently (odd/even sizes, or building vs plain item).
	-- Rotating the building also starts afresh: rotation can move the ghost, the cross follows it, and it should stay there rather than jump back.
	if cursor ~= nil then
		local centre = buildable and snappedCentre(proto, cursor, event.cursor_direction) or { x = cursor.x + baseX, y = cursor.y + baseY }
		local lock = s.lock
		if lock ~= nil and lock.expires >= game.tick and lock.cursor.x == cursor.x and lock.cursor.y == cursor.y and lock.direction == event.cursor_direction then
			baseX = baseX + (lock.centre.x - centre.x)
			baseY = baseY + (lock.centre.y - centre.y)
		else
			lock = { cursor = { x = cursor.x, y = cursor.y }, centre = centre, direction = event.cursor_direction }
			s.lock = lock
		end
		lock.expires = game.tick + ttl
	end

	local function draw(sprite, ox, oy, width, height, tint, layer)
		local args = {
			sprite = sprite,
			surface = player.surface,
			players = { player },
			sprite_width = width,
			sprite_height = height,
			tint = tint,
			render_layer = layer or CURSOR.render_layer,
			time_to_live = ttl,
		}
		if buildable then
			-- The game rotates a build-cursor target's offset with the held building. So give no offset there, and offset the sprite relative to the way it "faces" instead, facing a fixed point far to the north.
			args.target = { type = "build-cursor" }
			args.render_mode = "build-cursor"
			args.orientation_target = { cursor.x, cursor.y - CURSOR.far_north }
			args.oriented_offset = { ox, oy }
		else
			args.target = { type = "cursor", offset = { ox, oy } }
		end
		local obj = rendering.draw_sprite(args)
		if obj then s.renders[#s.renders + 1] = obj end
	end

	-- Disc first, and on a lower layer, so the icons draw on top of it. Only if there is anything to show.
	local any = false
	for _, names in pairs(neighbours) do any = any or #names > 0 end
	if any and helpers.is_valid_sprite_path(CURSOR.disc_sprite) then
		local a = CURSOR.disc_alpha
		draw(CURSOR.disc_sprite, baseX, baseY, CURSOR.disc_size, CURSOR.disc_size, { r = a, g = a, b = a, a = a }, CURSOR.disc_render_layer)
	end
	for key, names in pairs(neighbours) do
		local v = DIRECTION_VECTORS[key]
		for i, name in ipairs(names) do
			local dist = CURSOR.first_offset + (i - 1) * CURSOR.step
			local size = CURSOR.icon_size * (CURSOR.scale[i] or CURSOR.scale[#CURSOR.scale])
			local a = CURSOR.alpha[i] or CURSOR.alpha[#CURSOR.alpha]
			draw("item/" .. name, baseX + v[1] * dist, baseY + v[2] * dist, size, size, { r = a, g = a, b = a, a = a })
		end
	end
end

------------------------------------------------------------------------
-- Sketch B: quickbar.
------------------------------------------------------------------------

local function slotItemName(slot)
	if slot == nil then return nil end
	local name
	if slot.type == "item" and slot.item ~= nil then
		name = slot.item.name
	elseif slot.filter ~= nil then
		name = slot.filter.name
	end
	if name ~= nil and type(name) ~= "string" then name = name.name end
	return name
end

-- The set of items the quickbar HUD treats as "the same thing" when deciding which slot to sit above. Bounded, since rings and grids can be large.
-- wholeFamily (Handmade tables): every tier of this item, and every tier of each of its sideways variants.
-- Otherwise (Factoriopedia tables, where up/down just means the next row of unrelated things): only this item's own row.
local function familyOf(tables, itemName, wholeFamily)
	local family = { [itemName] = true }
	local function ring(dict, start, limit, visit)
		local current = start
		for _ = 1, limit do
			current = dict and dict[current]
			if current == nil or current == start then break end
			visit(current)
		end
	end
	local sideways = { itemName }
	for _, key in pairs{ "RIGHT", "LEFT" } do
		ring(tables[key], itemName, 12, function(n) sideways[#sideways + 1] = n end)
	end
	for _, variant in pairs(sideways) do
		family[variant] = true
		if wholeFamily then
			for _, key in pairs{ "UP", "DOWN" } do
				ring(tables[key], variant, 12, function(n) family[n] = true end)
			end
		end
	end
	return family
end

-- Returns (visibleRowCount, rowIndexOrNil, slotIndexOrNil). Rows are 1 = top.
-- Finds the leftmost slot holding any item of the family, so the HUD stays put while moving within a family.
local function findInQuickbar(player, family)
	local width = player.quick_bar_width or 10
	local rows = 0
	local foundRow, foundSlot
	for row = 1, QUICKBAR.max_rows do
		local page = player.get_active_quick_bar_page(row)
		if page == nil then break end
		rows = row
		for slot = 1, (foundSlot or width + 1) - 1 do
			-- Assumption: slot_index is 1-based within the page.
			local slotName = slotItemName(player.get_quick_bar_slot(page, slot))
			if slotName ~= nil and family[slotName] then
				foundRow, foundSlot = row, slot
				break
			end
		end
	end
	return math.max(rows, 1), foundRow, foundSlot
end

local function addCell(tbl, name, isCentre)
	if name ~= nil then
		local b = tbl.add{
			type = "sprite-button",
			sprite = "item/" .. name,
			style = isCentre and QUICKBAR.centre_style or QUICKBAR.cell_style,
		}
		b.ignored_by_interaction = true
	else
		local e = tbl.add{ type = "empty-widget" }
		e.style.width = QUICKBAR.slot_size
		e.style.height = QUICKBAR.slot_size
		e.ignored_by_interaction = true
	end
end

local function drawQuickbar(player, centreName, neighbours, tables, wholeFamily)
	local width = player.quick_bar_width or 10
	local rows, _, foundSlot = findInQuickbar(player, familyOf(tables or {}, centreName, wholeFamily))
	local inBar = foundSlot ~= nil
	local columnIndex = foundSlot or 0 -- 0 = imaginary "slot -1" left of the first slot.

	local scale = player.display_scale or 1
	local res = player.display_resolution
	local slot = QUICKBAR.slot_size * scale
	-- GUESSED position; mods can't ask where the quickbar is.
	local gap = QUICKBAR.half_gap * scale
	local blockWidth = width * slot + gap
	local blockLeft = (res.width - blockWidth) / 2 + QUICKBAR.left_offset * scale
	local colX = blockLeft + (columnIndex - 1) * slot
	if columnIndex > width / 2 then colX = colX + gap end
	local topRowY = res.height - QUICKBAR.bottom_margin * scale - rows * slot
	local centreY = topRowY - slot -- Centre cell sits one row above the topmost quickbar row.

	local upCount = STEPS.UP
	local downCount = inBar and 0 or STEPS.DOWN
	local side = math.max(STEPS.LEFT, STEPS.RIGHT)

	local frameX = colX - side * slot
	local frameY = centreY - upCount * slot
	local frame = player.gui.screen.add{ type = "frame", name = FRAME_NAME, style = QUICKBAR.frame_style }
	frame.ignored_by_interaction = true
	frame.location = { x = math.floor(frameX), y = math.floor(frameY) }
	local cols = side * 2 + 1
	local tbl = frame.add{ type = "table", column_count = cols, style = "slot_table" }
	tbl.ignored_by_interaction = true

	local left, right, up, down = neighbours.LEFT, neighbours.RIGHT, neighbours.UP, neighbours.DOWN
	-- Up rows: furthest first (top of the grid).
	for r = upCount, 1, -1 do
		for c = 1, cols do addCell(tbl, c == side + 1 and up[r] or nil, false) end
	end
	-- Centre row: left neighbours mirrored (nearest next to centre), centre, right neighbours.
	for c = 1, cols do
		if c <= side then
			addCell(tbl, left[side + 1 - c], false)
		elseif c == side + 1 then
			addCell(tbl, centreName, true)
		else
			addCell(tbl, right[c - side - 1], false)
		end
	end
	for r = 1, downCount do
		for c = 1, cols do addCell(tbl, c == side + 1 and down[r] or nil, false) end
	end
end

------------------------------------------------------------------------
-- Entry point and lifetime.
------------------------------------------------------------------------

---@param player LuaPlayer
---@param tablesFor fun(itemName: string): table, boolean Gives the direction-keyed (non-looping) transition table to use for the held item, and whether it is a Handmade one.
---@param event EventData.CustomInputEvent? The input event, for its cursor position.
function HudSketch.show(player, tablesFor, event)
	if player == nil or not player.valid then return end
	local s = state(player.index)
	clearAll(player, s)

	local mode = player.mod_settings["VariantHotkeys-hud-sketch"].value
	if mode == "none" then return end
	local name = heldItemName(player)
	if not validItem(name) then return end
	local ttl = player.mod_settings["VariantHotkeys-hud-sketch-ticks"].value
	local tables, wholeFamily = tablesFor(name)
	tables = tables or {}

	-- Never show the same item twice: a direction stops at the first item that is already on screen.
	local neighbours = {}
	local shown = { [name] = true }
	for _, key in ipairs{ "RIGHT", "LEFT", "UP", "DOWN" } do
		local list = {}
		for _, neighbour in ipairs(walk(tables, key, name)) do
			if shown[neighbour] then break end
			shown[neighbour] = true
			list[#list + 1] = neighbour
		end
		neighbours[key] = list
	end

	if mode == "cursor" or mode == "both" then drawCursor(player, s, neighbours, ttl, name, event) end
	if mode == "quickbar" or mode == "both" then drawQuickbar(player, name, neighbours, tables, wholeFamily) end
	s.expires = game.tick + ttl
end

script.on_nth_tick(10, function(event)
	if storage.hud_sketch == nil then return end
	for playerIndex, s in pairs(storage.hud_sketch) do
		if s.expires ~= nil and event.tick >= s.expires then
			clearAll(game.get_player(playerIndex), s)
		end
	end
end)

script.on_event(defines.events.on_player_removed, function(event)
	if storage.hud_sketch ~= nil then storage.hud_sketch[event.player_index] = nil end
end)

return HudSketch
