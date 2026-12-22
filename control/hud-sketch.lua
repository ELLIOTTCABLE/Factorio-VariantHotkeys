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

-- Sketch A (cursor). All distances in tiles.
local CURSOR = {
	first_offset = 1.3, -- Distance from the cursor to the nearest neighbour's centre.
	step = 1.1, -- Distance between successive neighbours.
	icon_size = 1.0, -- Width/height of the nearest icon, in tiles (uses sprite_width/sprite_height, so no need to know icon pixel size).
	scale = { 1.0, 0.8, 0.65 }, -- Size multiplier per step (1 = nearest).
	alpha = { 0.9, 0.6, 0.4 }, -- Opacity per step.
	counter_rotate = true, -- Snapped mode only: the game rotates "build-cursor" offsets by the held entity's direction; undo that so left stays left. Set false if the cross comes out rotated the wrong way.
	far_north = 100000, -- "build-oriented" mode: how far north (tiles) the fixed point the sprites face is. Large, so moving the mouse sideways doesn't visibly tilt them.
	render_layer = "cursor", -- RenderLayer 226, the highest named layer. Try "arrow" (190, the default) if this misbehaves.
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
	-- Also tweakable in-game: per-player settings VariantHotkeys-hud-sketch-nudge-x / -nudge-y (pixels, added at the end).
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

-- Rotates an offset by minus the given defines.direction (16 steps per turn), to cancel the rotation the game applies to "build-cursor" offsets.
local function unrotate(x, y, direction)
	local theta = (direction or 0) / 16 * 2 * math.pi
	local c, sn = math.cos(theta), math.sin(theta)
	return x * c + y * sn, -x * sn + y * c
end

-- Where the grid-snapped centre of a building of this item would be, given the raw cursor position. Our own guess at the game's snapping.
local function manualSnap(proto, pos)
	local w, h = 1, 1
	local entity = proto.place_result
	if entity ~= nil then w, h = entity.tile_width or 1, entity.tile_height or 1 end
	local function snap(v, size)
		if size % 2 == 1 then return math.floor(v) + 0.5 end -- Odd sizes centre on a tile.
		return math.floor(v + 0.5) -- Even sizes centre on a tile corner.
	end
	return { x = snap(pos.x, w), y = snap(pos.y, h) }
end

-- Snap experiments, chosen by the per-player setting VariantHotkeys-hud-sketch-snap-mode:
--   "raw"                   target = cursor (follows the mouse exactly)
--   "build-target"          target = build-cursor
--   "build-target-and-mode" target = build-cursor, render_mode = build-cursor (what the docs recommend)
--   "build-mode-only"       target = cursor, render_mode = build-cursor
--   "build-oriented"        target = build-cursor with no offset (so the game has nothing to rotate), render_mode = build-cursor; the offset is given as
--                           oriented_offset relative to a fixed point far to the north, so it should not turn when the held building is rotated
--   "manual-static"         target = a fixed map position we snap ourselves from the cursor position at keypress; does not follow the mouse
local function drawCursor(player, s, neighbours, ttl, centreName, event)
	local proto = prototypes.item[centreName]
	local mode = player.mod_settings["VariantHotkeys-hud-sketch-snap-mode"].value
	-- Things that aren't placed in the world have no ghost to line up with, so they always follow the mouse.
	if proto == nil or (proto.place_result == nil and proto.place_as_tile_result == nil) then mode = "raw" end
	local direction = event and event.cursor_direction
	local centre = (mode == "manual-static" and event and event.cursor_position) and manualSnap(proto, event.cursor_position) or nil
	if mode == "manual-static" and centre == nil then mode = "raw" end
	for key, names in pairs(neighbours) do
		local v = DIRECTION_VECTORS[key]
		for i, name in ipairs(names) do
			local dist = CURSOR.first_offset + (i - 1) * CURSOR.step
			local size = CURSOR.icon_size * (CURSOR.scale[i] or CURSOR.scale[#CURSOR.scale])
			local a = CURSOR.alpha[i] or CURSOR.alpha[#CURSOR.alpha]
			local ox, oy = v[1] * dist, v[2] * dist
			local target, renderMode
			local orientationTarget, orientedOffset
			if mode == "build-oriented" and event and event.cursor_position then
				target = { type = "build-cursor" }
				renderMode = "build-cursor"
				orientationTarget = { event.cursor_position.x, event.cursor_position.y - CURSOR.far_north }
				orientedOffset = { ox, oy }
			elseif mode == "manual-static" then
				target = { centre.x + ox, centre.y + oy }
			elseif mode == "build-target" or mode == "build-target-and-mode" then
				if CURSOR.counter_rotate then ox, oy = unrotate(ox, oy, direction) end
				target = { type = "build-cursor", offset = { ox, oy } }
				if mode == "build-target-and-mode" then renderMode = "build-cursor" end
			else
				target = { type = "cursor", offset = { ox, oy } }
				if mode == "build-mode-only" then renderMode = "build-cursor" end
			end
			local obj = rendering.draw_sprite{
				sprite = "item/" .. name,
				target = target,
				render_mode = renderMode,
				orientation_target = orientationTarget,
				oriented_offset = orientedOffset,
				surface = player.surface,
				players = { player },
				sprite_width = size,
				sprite_height = size,
				tint = { r = a, g = a, b = a, a = a }, -- Premultiplied alpha.
				render_layer = CURSOR.render_layer,
				time_to_live = ttl,
			}
			if obj then s.renders[#s.renders + 1] = obj end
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

-- The set of items related to this one: every tier of it, and every tier of each of its sideways neighbours. Bounded, since rings and grids can be large.
local function familyOf(tables, itemName)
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
		ring(tables[key], itemName, 8, function(n) sideways[#sideways + 1] = n end)
	end
	for _, variant in pairs(sideways) do
		family[variant] = true
		for _, key in pairs{ "UP", "DOWN" } do
			ring(tables[key], variant, 12, function(n) family[n] = true end)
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

local function drawQuickbar(player, centreName, neighbours, tables)
	local width = player.quick_bar_width or 10
	local rows, _, foundSlot = findInQuickbar(player, familyOf(tables or {}, centreName))
	local inBar = foundSlot ~= nil
	local columnIndex = foundSlot or 0 -- 0 = imaginary "slot -1" left of the first slot.

	local scale = player.display_scale or 1
	local res = player.display_resolution
	local slot = QUICKBAR.slot_size * scale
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

	local frameX = colX - side * slot + (tonumber(player.mod_settings["VariantHotkeys-hud-sketch-nudge-x"].value) or 0)
	local frameY = centreY - upCount * slot + (tonumber(player.mod_settings["VariantHotkeys-hud-sketch-nudge-y"].value) or 0)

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
---@param tables table Direction-keyed transition table for the player's current mode.
---@param event EventData.CustomInputEvent? The input event, for its cursor position and direction.
function HudSketch.show(player, tables, event)
	if player == nil or not player.valid then return end
	local s = state(player.index)
	clearAll(player, s)

	local mode = player.mod_settings["VariantHotkeys-hud-sketch"].value
	if mode == "none" then return end
	local name = heldItemName(player)
	if not validItem(name) then return end
	local ttl = player.mod_settings["VariantHotkeys-hud-sketch-ticks"].value

	local neighbours = {}
	for key in pairs(STEPS) do neighbours[key] = walk(tables, key, name) end

	if mode == "cursor" or mode == "both" then drawCursor(player, s, neighbours, ttl, name, event) end
	if mode == "quickbar" or mode == "both" then drawQuickbar(player, name, neighbours, tables) end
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
