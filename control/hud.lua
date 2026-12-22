-- The Variants HUD: after a hotkey press, briefly shows the items that can be switched to from the one now held. Variants left and right, tiers above.
-- The per-player setting VariantHotkeys-hud picks one of three forms:
--
-- "quickbar" and "panel" are a T of item slots in a GUI frame whose chrome is hidden. Hovering it for a moment shows the chrome (title, drag handle),
-- so it can be dragged; clicking an item in it switches to that item. "quickbar" sits above the quickbar and moves sideways to line up with the slot
-- holding that kind of item, and has an alignment guide to drag it into place with. "panel" is a single small T that stays where it is put.
--
-- "cursor" draws item icons in the world around the mouse cursor with LuaRendering, including the tiers below.
--
-- The HUD shows what the hotkeys would land on: control.lua hands it tables and a stepping rule that apply the same skipping of missing and
-- unresearched items. The one deliberate difference is that it never shows a wrap-around, even with looping on.

local Hud = {}

-- Set by control.lua: called with (player, itemName) when the player clicks an item in the quickbar HUD.
Hud.onPick = nil
-- Set by control.lua: given a player, returns the function Hud.show takes as tablesFor. Lets the HUD redraw itself without a hotkey press.
Hud.tablesFor = nil

------------------------------------------------------------------------
-- Tweakable constants.
------------------------------------------------------------------------

-- How many neighbours to show in each direction.
local STEPS = { LEFT = 3, RIGHT = 3, UP = 3, DOWN = 2 }

-- The cursor form. All distances and sizes are in tiles, the same for every kind of item, so the cross doesn't change size while cycling.
local CURSOR = {
	first_offset = 1.8, -- Distance from the centre to the nearest neighbour's centre. Leaves half an icon of breathing room around the held ghost.
	step = 1.1, -- Distance between successive neighbours.
	icon_size = 1.0, -- Width/height of the nearest icon.
	scale = { 1.0, 0.8, 0.65 }, -- Size multiplier per step (1 = nearest).
	alpha = { 0.9, 0.6, 0.4 }, -- Icon opacity per step.
	far_north = 100000, -- For buildings: how far north (tiles) the fixed point the sprites face is. This is what stops the cross turning when the building is rotated.
	render_layer = "226", -- Icons: the "cursor" layer, the highest named one.
	-- For items that aren't placed in the world, the game draws the held icon with its top-left corner at the mouse pointer, and mods can't ask where. Measured from a screenshot, so a GUESS.
	item_centre_px = { 16, 18 }, -- From the pointer tip to the centre of the held icon (right, down), in pixels.
	pixels_per_tile = 32, -- At zoom 1.
}

-- The quickbar and panel forms. Sizes are in GUI units (pixels at display scale 1).
local QUICKBAR = {
	slot_size = 40, -- Width/height of one quickbar slot (style "slot_button" is size 40).
	header_height = 28, -- Height reserved for the title row. Reserved even while it is hidden, so nothing shifts when it appears.
	header_gap = 9, -- Space between the title row and the inset area. Measured against a stock window in a screenshot, to match its spacing.
	bar_gap = 4, -- The quickbar is two tables of slots side by side with this much space between them (core style "quick_bar_inner_panel", horizontal_spacing = 4).
	guide_height = 20, -- Height of the alignment guide's half-slots.
	panel_delay = 40, -- Ticks the mouse must stay over the T before the chrome appears.
	leave_grace = 10, -- Ticks the mouse may be off the HUD (e.g. crossing a gap) before it counts as having left.
	guide_linger = 30, -- Ticks the alignment guide stays after the mouse leaves the title bar.
	-- The outer frame is always invisible (so the area around the guide stays see-through). Inside it is an ordinary window, made of these stock styles,
	-- which all switch to the hidden style while only the T shows.
	hidden_style = "invisible_frame",
	window_style = "frame", -- The window itself, left exactly as the game defines it.
	window_padding = { top = 4, right = 8, bottom = 8, left = 8 }, -- That style's padding, copied from core/prototypes/style.lua ("frame"). The game won't report it at runtime.
	inset_style = "deep_frame_in_shallow_frame", -- The dark inset area inside the window.
	half_style = "shortcut_bar_inner_panel", -- Each half of the grid: a faint square for every empty cell, as in the game's own shortcut bar.
	cell_style = "slot_button",
	centre_style = "yellow_slot_button",
	guide_style = "slot_button",
	title = "Variants HUD",
	info_tooltip = "Shows the variants and tiers of the item in your cursor, above a matching slot in your quickbar. "
		.. "It always renders above whichever slot holds that kind of item.\n\n"
		.. "To line this panel up with your quickbar: hover over this title bar, and a row of half-height 'alignment slots' appear below; "
		.. "drag this panel until those cover the top half of your quickbar's top row.\n\n"
		.. "(If you'd rather this panel stayed in one place, set \"Variants HUD\" to \"Simple panel\" in the mod's settings.)",
	info_tooltip_free = "This shows the variants and tiers of the item in your cursor. Drag it wherever you like.\n\n"
		.. "It can also sit above your quickbar and follow the slot holding that kind of item: set \"Variants HUD\" to \"Quickbar panel\" in the mod's settings.",
	-- Where the frame goes until the player has dragged it. GUESSES; mods can't ask where the quickbar is.
	bottom_margin = 8, -- Gap between the bottom of the screen and the bottom quickbar row.
	max_rows = 4, -- Screen rows probed with get_active_quick_bar_page.
}

local FRAME_NAME = "VariantHotkeys-hud"
-- Extra columns either side of the quickbar's own. On the left: room for neighbours spilling leftwards, then the imaginary "slot -1" used for items
-- that aren't on the bar. On the right: room for neighbours spilling rightwards.
local SPILL_COLUMNS = math.max(STEPS.LEFT, STEPS.RIGHT)
local LEFT_COLUMNS = SPILL_COLUMNS + 1

------------------------------------------------------------------------
-- Helpers.
------------------------------------------------------------------------

local function state(playerIndex)
	storage.hud = storage.hud or {}
	local s = storage.hud[playerIndex]
	if s == nil then
		s = { renders = {}, expires = nil, mode = "tee" }
		storage.hud[playerIndex] = s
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
---@param step (fun(name: string, key: string): string?)? How to get from one item to the next, if it is more than a lookup in `tables` (see control.lua).
local function walk(tables, key, start, step)
	local result = {}
	local dict = tables and tables[key]
	if dict == nil then return result end
	local current = start
	for _ = 1, STEPS[key] do
		local nextName
		if step ~= nil then nextName = step(current, key) else nextName = dict[current] end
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

local function getFrame(player)
	if player == nil or not player.valid then return nil end
	local frame = player.gui.screen[FRAME_NAME]
	if frame == nil or not frame.valid then return nil end
	-- A frame saved by an earlier version may have a different layout inside; throw it away rather than trip over it.
	if frame.body == nil or frame.body.chrome == nil or frame.body.stage == nil or frame.body.guide == nil or frame.tags.size == nil then
		frame.destroy()
		return nil
	end
	return frame
end

local function clearFrame(player, s)
	local frame = getFrame(player)
	if frame ~= nil then frame.destroy() end
	s.mode = "tee"
	s.inside = false
	s.insideSince = nil
end

local function clearAll(player, s)
	clearRenders(s)
	clearFrame(player, s)
	s.cursorLast = nil
	s.expires = nil
end

------------------------------------------------------------------------
-- The cursor form.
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

---@param cursor MapPosition? Where the mouse is on the map, if known.
---@param direction defines.direction? Which way the held building faces, if known.
local function drawCursor(player, s, neighbours, ttl, centreName, cursor, direction)
	local proto = prototypes.item[centreName]
	-- Buildings and tiles: centre on the game's grid-snapped build position. Everything else: centre on the held icon beside the mouse pointer.
	local buildable = proto ~= nil and (proto.place_result ~= nil or proto.place_as_tile_result ~= nil) and cursor ~= nil
	local baseX, baseY = 0, 0
	if not buildable then
		local tilesPerPixel = 1 / (CURSOR.pixels_per_tile * (player.zoom or 1))
		baseX = CURSOR.item_centre_px[1] * tilesPerPixel
		baseY = CURSOR.item_centre_px[2] * tilesPerPixel
	end

	-- Keep the cross where it first appeared for as long as the mouse hasn't moved. Otherwise it would shift by half a tile whenever the game snaps the
	-- ghost differently: for the next item (odd/even sizes, or building vs plain item), or for the same building after it is rotated.
	if cursor ~= nil then
		local centre = buildable and snappedCentre(proto, cursor, direction) or { x = cursor.x + baseX, y = cursor.y + baseY }
		local lock = s.lock
		if lock ~= nil and lock.expires >= game.tick and lock.cursor.x == cursor.x and lock.cursor.y == cursor.y then
			baseX = baseX + (lock.centre.x - centre.x)
			baseY = baseY + (lock.centre.y - centre.y)
		else
			lock = { cursor = { x = cursor.x, y = cursor.y }, centre = centre }
			s.lock = lock
		end
		lock.expires = game.tick + ttl
	end

	local function draw(sprite, ox, oy, width, height, tint)
		local args = {
			sprite = sprite,
			surface = player.surface,
			players = { player },
			sprite_width = width,
			sprite_height = height,
			tint = tint,
			render_layer = CURSOR.render_layer,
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

-- The held building is about to be rotated: redraw the cross for the direction it will have, so the position lock can cancel out any change in snapping.
local function redrawCursorAfterRotation(event, quarterTurns)
	local player = game.get_player(event.player_index)
	if player == nil then return end
	local s = state(event.player_index)
	local last = s.cursorLast
	if last == nil or s.expires == nil or s.expires <= event.tick or event.cursor_position == nil then return end
	-- GUESS: this event arrives before the game rotates, and rotating moves on by a quarter turn (4 of the 16 directions).
	local direction = ((event.cursor_direction or 0) + 4 * quarterTurns) % 16
	clearRenders(s)
	drawCursor(player, s, last.neighbours, s.expires - event.tick, last.name, event.cursor_position, direction)
end

------------------------------------------------------------------------
-- The quickbar and panel forms.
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

-- Returns (visibleRowCount, slotIndexOrNil): the leftmost slot holding any item of the family, so the HUD stays put while moving within a family.
local function findInQuickbar(player, family)
	local width = player.quick_bar_width or 10
	local rows = 0
	local foundSlot
	for row = 1, QUICKBAR.max_rows do
		local page = player.get_active_quick_bar_page(row)
		if page == nil then break end
		rows = row
		for slot = 1, (foundSlot or width + 1) - 1 do
			-- Assumption: slot_index is 1-based within the page.
			local slotName = slotItemName(player.get_quick_bar_slot(page, slot))
			if slotName ~= nil and family[slotName] then
				foundSlot = slot
				break
			end
		end
	end
	return math.max(rows, 1), foundSlot
end

-- The frame's layout is the same in both modes, so the T never moves when the chrome appears. The outer frame is always invisible, with no padding:
--   chrome     a backdrop: an ordinary window with the game's stock style, of a fixed size, invisible while only the T shows.
--     header   the title and drag handle.
--   stage      always invisible. Drawn over the backdrop (see createFrame), so the grid appears inside the window without being inside it.
--              The T used to sit inside the window itself, but the stock window style pushes its contents a pixel or two inward, beyond its
--              padding, which made the T jump whenever the chrome appeared (found by testing).
--     inset    the dark inset area, holding the grid as sectors side by side, with the same gap between them as between the quickbar's two halves.
--       extra  LEFT_COLUMNS columns to the left of the quickbar
--       first  the first half of the quickbar's slots
--       second the second half of the quickbar's slots
--       spill  SPILL_COLUMNS columns to the right of the quickbar
--              Each sector has STEPS.UP rows of tiers above, then the row holding the held item and its variants.
--   guide      a row of half-height slots under the quickbar's columns, only visible in panel mode while the mouse is on the title bar. Nothing comes below it.
-- The game draws mod GUIs over the quickbar, so the player drags the panel until the guide's half-slots cover the top halves of their quickbar's top
-- row. The T's centre row is then above the bar, separated from it by the window's bottom edge.

---@param showGuide boolean? Whether the alignment guide should show (only ever in panel mode): true while the mouse is on the title bar.
local function applyMode(frame, panel, showGuide)
	local body = frame.body
	-- The window backdrop. Its size is fixed, so whatever its style does to its own contents (only the title row) cannot move anything else.
	local chrome = body.chrome
	local size = frame.tags.size
	local padding = frame.tags.padding
	chrome.style = panel and QUICKBAR.window_style or QUICKBAR.hidden_style
	chrome.style.width = size.width
	chrome.style.height = size.height
	chrome.style.top_padding = padding.top
	chrome.style.right_padding = padding.right
	chrome.style.bottom_padding = padding.bottom
	chrome.style.left_padding = padding.left
	chrome.header.visible = panel
	-- While only the T shows, the empty parts let clicks through to the world. As a panel, it behaves as a panel.
	-- A click-through container makes everything inside it deaf to the mouse as well (found by testing); that is fine for the backdrop, whose
	-- contents are hidden then anyway, but the containers around the T must never be click-through, only its empty cells.
	chrome.ignored_by_interaction = not panel
	-- The inset and the cell backgrounds sit around the T, but restyling these two does not move it (found by testing).
	local inset = body.stage.inset
	inset.style = panel and QUICKBAR.inset_style or QUICKBAR.hidden_style
	inset.style.padding = 0
	for _, half in pairs(inset.halves.children) do
		half.style = panel and QUICKBAR.half_style or QUICKBAR.hidden_style
		half.style.padding = 0
		for _, child in pairs(half.grid.children) do
			if child.type == "empty-widget" then child.ignored_by_interaction = not panel end
		end
	end
	body.guide.visible = panel and showGuide == true and frame.tags.matched == true
end

local function addSpacer(parent, name, width, height, panel)
	local e = parent.add{ type = "empty-widget", name = name }
	e.style.width = width
	e.style.height = height
	e.ignored_by_interaction = not panel
	e.raise_hover_events = true
	return e
end

local function addItemCell(parent, name, isCentre)
	local b = parent.add{
		type = "sprite-button",
		sprite = "item/" .. name,
		style = isCentre and QUICKBAR.centre_style or QUICKBAR.cell_style,
		tags = { VariantHotkeys_hud_item = name },
	}
	b.raise_hover_events = true
	return b
end

-- sectors: the grid's sectors left to right, each { name, columns }: the extra columns, then the quickbar's first and second halves.
---@param matched boolean Whether this layout lines up with the quickbar (and so has an alignment guide).
---@param layoutKey string Identifies this layout, so a frame made for a different one can be told apart and rebuilt.
local function createFrame(player, sectors, matched, layoutKey)
	local totalColumns = 0
	for _, sector in ipairs(sectors) do totalColumns = totalColumns + sector.columns end
	local slot = QUICKBAR.slot_size
	local frame = player.gui.screen.add{ type = "frame", name = FRAME_NAME, style = QUICKBAR.hidden_style }
	frame.raise_hover_events = true
	local body = frame.add{ type = "flow", name = "body", direction = "vertical" }
	body.style.vertical_spacing = 0
	body.raise_hover_events = true

	-- The window's padding and overall size, worked out from the game's definition of its style. Both the backdrop and the stage are laid out from these.
	local padding = QUICKBAR.window_padding
	local gridWidth = totalColumns * slot + (#sectors - 1) * QUICKBAR.bar_gap
	local gridHeight = (STEPS.UP + 1) * slot
	local size = {
		width = padding.left + gridWidth + padding.right,
		height = padding.top + QUICKBAR.header_height + QUICKBAR.header_gap + gridHeight + padding.bottom,
	}

	-- The backdrop: an ordinary window of exactly that size, holding only the title row.
	local chrome = body.add{ type = "frame", name = "chrome", direction = "vertical", style = QUICKBAR.hidden_style }
	chrome.raise_hover_events = true
	local header = chrome.add{ type = "flow", name = "header", direction = "horizontal" }
	header.style.height = QUICKBAR.header_height
	header.style.width = gridWidth
	header.style.vertical_align = "center"
	header.raise_hover_events = true
	local title = header.add{ type = "label", name = "title", caption = QUICKBAR.title, style = "frame_title" }
	title.drag_target = frame
	title.raise_hover_events = true
	-- The game's own blue "i" icon (the sprite named "info", as shown beside settings that have a description), with an ordinary tooltip.
	local info = header.add{ type = "label", name = "info", caption = "[img=info]", tooltip = matched and QUICKBAR.info_tooltip or QUICKBAR.info_tooltip_free }
	info.raise_hover_events = true
	local drag = header.add{ type = "empty-widget", name = "drag", style = "draggable_space_header" }
	drag.style.horizontally_stretchable = true
	drag.style.height = 24
	drag.drag_target = frame
	drag.raise_hover_events = true

	-- The stage: an always-invisible frame holding the grid, pulled up over the backdrop with a negative top margin so the grid sits where the
	-- window's content area is. It comes after the backdrop, so it draws on top of it. Its margins are the same whether or not the chrome shows.
	local stage = body.add{ type = "frame", name = "stage", direction = "vertical", style = QUICKBAR.hidden_style }
	stage.style.top_margin = -(gridHeight + padding.bottom)
	stage.style.left_margin = padding.left
	stage.style.bottom_margin = padding.bottom
	stage.raise_hover_events = true

	local inset = stage.add{ type = "frame", name = "inset", direction = "horizontal", style = QUICKBAR.hidden_style }
	inset.raise_hover_events = true
	local halves = inset.add{ type = "flow", name = "halves", direction = "horizontal" }
	halves.style.horizontal_spacing = QUICKBAR.bar_gap
	halves.raise_hover_events = true
	for _, sector in ipairs(sectors) do
		local half = halves.add{ type = "frame", name = sector.name, direction = "vertical", style = QUICKBAR.hidden_style }
		half.raise_hover_events = true
		local grid = half.add{ type = "table", name = "grid", column_count = sector.columns, style = "slot_table" }
		grid.raise_hover_events = true
	end

	-- The guide: half-slots under the quickbar's own columns only, with the same gap between its two halves as the quickbar has.
	local guide = body.add{ type = "flow", name = "guide", direction = "horizontal" }
	guide.style.horizontal_spacing = 0
	guide.raise_hover_events = true
	addSpacer(guide, "spacer", padding.left + sectors[1].columns * slot, QUICKBAR.guide_height, false)
	for i = 2, #sectors do
		if sectors[i].quickbar then
			addSpacer(guide, nil, QUICKBAR.bar_gap, QUICKBAR.guide_height, false)
			for _ = 1, sectors[i].columns do
				local g = guide.add{ type = "sprite-button", style = QUICKBAR.guide_style }
				g.style.height = QUICKBAR.guide_height
				g.ignored_by_interaction = true
			end
		end
	end

	frame.tags = { padding = padding, size = size, matched = matched, layout = layoutKey }
	return frame
end

-- The positions this player has dragged the frame to, one per kind of layout: { matched = {x, y}, free = {x, y} }.
local function storedLocations(playerIndex)
	storage.hud_location = storage.hud_location or {}
	local stored = storage.hud_location[playerIndex]
	-- Development versions stored a single bare position; start again rather than misread it.
	if stored == nil or stored.x ~= nil then
		stored = {}
		storage.hud_location[playerIndex] = stored
	end
	return stored
end

-- Where to put the frame until the player has dragged it somewhere: a guess that centres the quickbar's slots on screen.
local function guessLocation(player, frame, rows, width, matched)
	local scale = player.display_scale or 1
	local res = player.display_resolution
	local slot = QUICKBAR.slot_size * scale
	local padding = frame.tags.padding
	local firstSlotX = (res.width - width * slot - QUICKBAR.bar_gap * scale) / 2
	local topRowY = res.height - QUICKBAR.bottom_margin * scale - rows * slot
	if not matched then
		-- Not tied to the quickbar: centred, a little above where two rows of quickbar would be.
		local size = frame.tags.size
		return {
			x = math.floor((res.width - size.width * scale) / 2),
			y = math.floor(res.height - (QUICKBAR.bottom_margin + size.height) * scale - 3 * slot),
		}
	end
	return {
		x = math.floor(firstSlotX - LEFT_COLUMNS * slot - (padding.left + QUICKBAR.bar_gap) * scale),
		y = math.floor(topRowY - (STEPS.UP + 1) * slot - (padding.top + QUICKBAR.header_height + QUICKBAR.header_gap + padding.bottom) * scale),
	}
end

---@param matched boolean True for the "quickbar" form, which lines up with quickbar slots; false for the "panel" form.
local function drawFrame(player, s, centreName, neighbours, tables, wholeFamily, matched)
	local width = player.quick_bar_width or 10
	local rows, sectors, columns, anchorColumn = 1, nil, nil, nil
	if matched then
		local foundSlot
		rows, foundSlot = findInQuickbar(player, familyOf(tables or {}, centreName, wholeFamily))
		-- The quickbar is drawn as two tables of slots with a small gap between them, so the grid is split the same way, with the extra columns on
		-- each side as sectors of their own.
		local firstHalf = math.floor(width / 2)
		sectors = {
			{ name = "extra", columns = LEFT_COLUMNS },
			{ name = "first", columns = firstHalf, quickbar = true },
			{ name = "second", columns = width - firstHalf, quickbar = true },
			{ name = "spill", columns = SPILL_COLUMNS },
		}
		columns = LEFT_COLUMNS + width + SPILL_COLUMNS
		anchorColumn = LEFT_COLUMNS + (foundSlot or 0) -- Not on the bar: the imaginary "slot -1", just left of the first slot.
	else
		-- Not matched to the quickbar: one small grid, just big enough for a single T, which never moves.
		sectors = { { name = "free", columns = 2 * SPILL_COLUMNS + 1 } }
		columns = 2 * SPILL_COLUMNS + 1
		anchorColumn = SPILL_COLUMNS + 1
	end
	local layoutKey = (matched and "matched" or "free") .. columns
	local slot = QUICKBAR.slot_size
	local panel = s.mode == "panel"

	local frame = getFrame(player)
	if frame ~= nil and frame.tags.layout ~= layoutKey then
		frame.destroy()
		frame = nil
	end
	if frame == nil then
		frame = createFrame(player, sectors, matched, layoutKey)
		-- Each kind of layout remembers its own position, since they are different sizes and the player puts them in different places.
		local saved = storedLocations(player.index)[matched and "matched" or "free"]
		frame.location = saved or guessLocation(player, frame, rows, width, matched)
	end

	local left, right, up = neighbours.LEFT, neighbours.RIGHT, neighbours.UP
	local halves = frame.body.stage.inset.halves
	-- Which sector's table each column belongs to. Each table fills row by row, so adding a whole row's cells in column order puts each in the right one.
	local gridOfColumn = {}
	for _, sector in ipairs(sectors) do
		local grid = halves[sector.name].grid
		grid.clear()
		for _ = 1, sector.columns do gridOfColumn[#gridOfColumn + 1] = grid end
	end
	local function gridFor(c) return gridOfColumn[c] end
	-- Tier rows: furthest first (top of the grid).
	for r = STEPS.UP, 1, -1 do
		for c = 1, columns do
			if c == anchorColumn and up[r] ~= nil then addItemCell(gridFor(c), up[r], false) else addSpacer(gridFor(c), nil, slot, slot, panel) end
		end
	end
	-- The held item's row, with its variants either side.
	for c = 1, columns do
		local d = c - anchorColumn
		local name
		if d == 0 then name = centreName elseif d < 0 then name = left[-d] else name = right[d] end
		if name ~= nil then addItemCell(gridFor(c), name, d == 0) else addSpacer(gridFor(c), nil, slot, slot, panel) end
	end
	-- Tiers below are not shown: the frame has to end at the alignment guide, which sits on the quickbar.

	applyMode(frame, panel, s.overHandle)
end

------------------------------------------------------------------------
-- Entry point and lifetime.
------------------------------------------------------------------------

-- Draws the HUDs for whatever the player holds now, to last `ttl` more ticks. Leaves the timeout itself alone. Returns whether anything is showing.
---@param player LuaPlayer
---@param tablesFor fun(itemName: string): table, boolean, function? Gives the direction-keyed (non-looping) transition table to use for the held item, whether it is a Handmade one, and optionally a stepping rule (see walk).
---@param cursor MapPosition? Where the mouse is on the map, if known.
---@param direction defines.direction? Which way the held building faces, if known.
---@param ttl integer
local function draw(player, s, tablesFor, cursor, direction, ttl)
	clearRenders(s)

	local mode = player.mod_settings["VariantHotkeys-hud"].value
	local name = heldItemName(player)
	if mode == "off" or not validItem(name) then
		clearAll(player, s)
		s.shownName = nil
		return false
	end
	s.shownName = name
	local tables, wholeFamily, step = tablesFor(name)
	tables = tables or {}

	-- Never show the same item twice: a direction stops at the first item that is already on screen.
	local neighbours = {}
	local shown = { [name] = true }
	for _, key in ipairs{ "RIGHT", "LEFT", "UP", "DOWN" } do
		local list = {}
		for _, neighbour in ipairs(walk(tables, key, name, step)) do
			if shown[neighbour] then break end
			shown[neighbour] = true
			list[#list + 1] = neighbour
		end
		neighbours[key] = list
	end

	if mode == "cursor" then
		drawCursor(player, s, neighbours, ttl, name, cursor, direction)
		s.cursorLast = { name = name, neighbours = neighbours }
	else
		s.cursorLast = nil
	end
	if mode == "quickbar" or mode == "panel" then
		drawFrame(player, s, name, neighbours, tables, wholeFamily, mode == "quickbar")
	else
		clearFrame(player, s)
	end
	return true
end

-- Called by control.lua after one of the mod's hotkeys (or a click in the quickbar HUD): show the HUDs and restart the timeout.
---@param player LuaPlayer
---@param tablesFor fun(itemName: string): table, boolean
---@param event EventData.CustomInputEvent? The input event, for its cursor position and direction.
function Hud.show(player, tablesFor, event)
	if player == nil or not player.valid then return end
	local s = state(player.index)
	if event ~= nil and event.cursor_position ~= nil then
		s.lastCursor = { position = { x = event.cursor_position.x, y = event.cursor_position.y }, direction = event.cursor_direction }
	end
	local last = s.lastCursor
	local ttl = player.mod_settings["VariantHotkeys-hud-ticks"].value
	if draw(player, s, tablesFor, last and last.position, last and last.direction, ttl) then
		s.ttl = ttl
		s.expires = game.tick + ttl
	end
end

-- While a HUD is showing, follow the cursor: if the player comes to hold a different item by any other means (pipette, quickbar, inventory), redraw
-- for that item. This does not restart the timeout; only the mod's own hotkeys do.
script.on_event(defines.events.on_player_cursor_stack_changed, function(event)
	if Hud.tablesFor == nil or storage.hud == nil then return end
	local s = storage.hud[event.player_index]
	if s == nil or s.expires == nil or s.expires <= event.tick then return end
	local player = game.get_player(event.player_index)
	if player == nil then return end
	-- This event also fires when only the count changes (every belt placed), so do nothing unless the item itself is different.
	if heldItemName(player) == s.shownName then return end
	local last = s.lastCursor
	draw(player, s, Hud.tablesFor(player), last and last.position, last and last.direction, s.expires - event.tick)
end)

-- Is this GUI element part of our frame?
local function isOurs(element)
	if element == nil or not element.valid or element.get_mod() ~= script.mod_name then return false end
	local e = element
	while e ~= nil do
		if e.name == FRAME_NAME then return true end
		e = e.parent
	end
	return false
end

-- The alignment guide shows while the mouse is on the title bar (the title, the info icon or the drag handle), which is also where it is while
-- dragging. It lingers for a moment after the mouse leaves, so it doesn't flicker as the mouse crosses the gaps between those elements.
local function setOverHandle(event, over)
	local name = event.element.name
	if name ~= "title" and name ~= "info" and name ~= "drag" then return end
	local s = state(event.player_index)
	if over then
		s.overHandle = true
		s.guideHideAt = nil
		local frame = getFrame(game.get_player(event.player_index))
		if frame ~= nil then frame.body.guide.visible = s.mode == "panel" and frame.tags.matched == true end
	else
		-- Keep overHandle set until the linger runs out; the tick handler hides the guide then.
		s.guideHideAt = event.tick + QUICKBAR.guide_linger
	end
end

script.on_event(defines.events.on_gui_hover, function(event)
	if not isOurs(event.element) then return end
	local s = state(event.player_index)
	s.inside = true
	s.insideSince = s.insideSince or event.tick
	setOverHandle(event, true)
end)

script.on_event(defines.events.on_gui_leave, function(event)
	if not isOurs(event.element) then return end
	local s = state(event.player_index)
	s.inside = false
	s.leftAt = event.tick
	setOverHandle(event, false)
end)

script.on_event(defines.events.on_gui_location_changed, function(event)
	local element = event.element
	if element == nil or not element.valid or element.name ~= FRAME_NAME or element.get_mod() ~= script.mod_name then return end
	local kind = element.tags.matched and "matched" or "free"
	storedLocations(event.player_index)[kind] = { x = element.location.x, y = element.location.y }
end)

script.on_event(defines.events.on_gui_click, function(event)
	local element = event.element
	if element == nil or not element.valid or element.get_mod() ~= script.mod_name then return end
	local name = element.tags and element.tags.VariantHotkeys_hud_item
	if name == nil or Hud.onPick == nil then return end
	local player = game.get_player(event.player_index)
	if player ~= nil then Hud.onPick(player, name) end
end)

script.on_nth_tick(5, function(event)
	if storage.hud == nil then return end
	local tick = event.tick
	for playerIndex, s in pairs(storage.hud) do
		if s.expires ~= nil then
			local player = game.get_player(playerIndex)
			local frame = getFrame(player)
			if frame ~= nil then
				if s.guideHideAt ~= nil and tick >= s.guideHideAt then
					-- The mouse left the title bar a moment ago and hasn't come back: hide the alignment guide.
					s.guideHideAt = nil
					s.overHandle = false
					frame.body.guide.visible = false
				end
				if s.inside then
					-- The mouse is over the HUD: keep it, and after a moment show the chrome.
					s.expires = tick + (s.ttl or 90)
					if s.mode ~= "panel" and tick - (s.insideSince or tick) >= QUICKBAR.panel_delay then
						s.mode = "panel"
						applyMode(frame, true, s.overHandle)
					end
				elseif s.insideSince ~= nil and tick - (s.leftAt or tick) > QUICKBAR.leave_grace then
					-- It has properly left: start the countdown from when it left.
					s.insideSince = nil
					s.expires = (s.leftAt or tick) + (s.ttl or 90)
				end
			end
			if tick >= s.expires then
				clearAll(player, s)
			end
		end
	end
end)

script.on_event("VariantHotkeys-hud-rotate", function(event) redrawCursorAfterRotation(event, 1) end)
script.on_event("VariantHotkeys-hud-reverse-rotate", function(event) redrawCursorAfterRotation(event, -1) end)

script.on_event(defines.events.on_player_removed, function(event)
	if storage.hud ~= nil then storage.hud[event.player_index] = nil end
	if storage.hud_location ~= nil then storage.hud_location[event.player_index] = nil end
end)

return Hud
