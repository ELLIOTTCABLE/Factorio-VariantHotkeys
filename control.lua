local HandmadeModes = require("control/handmade-arrangement")
local FactoriopediaModes = require("control/factoriopedia-arrangements")
require("control/legacy-settings") -- Carries over players' choice from the old Mode setting.
local Hud = require("control/hud")

------------------------------------------------------------------------
-- Functions to change held item/ghost.
------------------------------------------------------------------------

---@param ent LuaEntity | nil
---@param entProt LuaEntityPrototype|LuaTilePrototype
---@return ItemIDAndQualityIDPair | nil
local function entityProtToItem(ent, entProt)
	-- Returns item associated with this entity.
	-- Entity could be something you placed (eg transport belt), a mineable (eg iron ore), or a ghost building/tile.
	if entProt.items_to_place_this ~= nil and #entProt.items_to_place_this ~= 0 then
		local itemToPlace = entProt.items_to_place_this[1]
		return {name = itemToPlace.name, quality = itemToPlace.quality}
	elseif entProt.mineable_properties ~= nil
		and entProt.mineable_properties.minable
		and entProt.mineable_properties.products ~= nil
		and #entProt.mineable_properties.products ~= 0
		and entProt.mineable_properties.products[1].type == "item" then
		return {name = entProt.mineable_properties.products[1].name, quality = nil}
	elseif (entProt.type == "entity-ghost" or entProt.type == "tile-ghost") and ent ~= nil then
		local ghostProt = ent.ghost_prototype
		return entityProtToItem(nil, ghostProt)
	end
end

---@param player LuaPlayer
---@param item ItemIDAndQualityIDPair
local function showSwitchMessage(player, item)
	if player.mod_settings["VariantHotkeys-switch-message"].value then
		local itemProt = prototypes.item[item.name]
		if itemProt ~= nil and itemProt.localised_name ~= nil then
			player.clear_local_flying_texts()
			player.create_local_flying_text{text = itemProt.localised_name, create_at_cursor = true} -- Can't specify speed or time to live if create_at_cursor is true.
		end
	end
end

---@param player LuaPlayer
---@param item ItemIDAndQualityIDPair
local function switchToItemOrGhost(player, item)
	player.clear_cursor() -- Do this before anything else, to put held items back into inventory.
	-- Given player and item name, switch to item or ghost with that itemName, depending if player has that item.
	-- Use the game's own pipette rather than moving the stack ourselves, so this behaves like pressing the pipette key on that item: the inventory slot gets the "hand" marker (so clearing the cursor puts the stack back where it came from), and on_player_pipette is raised for other mods.
	-- Passing allow_ghost = true gives a ghost if the player doesn't have the item, including in remote view.
	if not player.pipette(prototypes.item[item.name], item.quality, true) then
		-- Pipette found nothing to put in the cursor, so put a ghost there ourselves.
		player.cursor_ghost = item
	end
	showSwitchMessage(player, item)
end

---@param player LuaPlayer
---@return ItemIDAndQualityIDPair | nil
local function getPlayerHeldItem(player)
	-- Returns name and quality of item or ghost that player is holding, or nil if they are not holding anything.
	if player.cursor_stack ~= nil and player.cursor_stack.valid_for_read then
		return { name = player.cursor_stack.name, quality = player.cursor_stack.quality }
	elseif player.cursor_ghost ~= nil then
		local name = player.cursor_ghost.name
		if type(name) ~= "string" then name = name.name end -- Weird.
		return { name = player.cursor_ghost.name.name, quality = player.cursor_ghost.quality }
	else
		--No held item or ghost.
		-- Would be nice to be able to move between signals in the cursor, but I can't see any way to do that with the API.
	end
end

---@param player LuaPlayer
---@param transitionDict { string: string }
local function tryChangeFrom(player, transitionDict, startItem)
	local newItemName = transitionDict[startItem.name]
	if prototypes.item[newItemName] == nil then
		--player.print("tried to switch to non-existent item: " .. (newItemName or "nil"))
		return
	end
	if newItemName ~= nil then
		--player.print("switching to " .. (newItemName or "nil"))
		local newItem  = {name = newItemName, quality = startItem.quality}
		switchToItemOrGhost(player, newItem)
		return
	end
end

---@param player LuaPlayer
---@param transitionsFor fun(startItemName: string): { string: string }
local function tryChangeItem(player, transitionsFor)
	-- Given player and a function giving the transition dict to use when starting from a given item, try to change held item/ghost.
	local held = getPlayerHeldItem(player)
	if held ~= nil and held.name ~= nil then
		--game.print("held item: " .. serpent.line(held))
		if not player.mod_settings["VariantHotkeys-keep-held-quality"].value then held.quality = nil end -- No quality means normal quality.
		tryChangeFrom(player, transitionsFor(held.name), held)
	elseif player.selected ~= nil then
		-- If nothing held, look at selected entity, if any.
		--player.print("selected entity: " .. serpent.line(player.selected))
		local item = entityProtToItem(player.selected, player.selected.prototype)
		-- TODO maybe handle non-ghost tiles. Would need to check what's under cursor, not player.selected.
		if item ~= nil then
			-- The entity's items_to_place_this don't carry a quality, so take it from the entity (or ghost) itself.
			if player.mod_settings["VariantHotkeys-match-hovered-quality"].value then item.quality = player.selected.quality end
			tryChangeFrom(player, transitionsFor(item.name), item)
		end
	else
		--player.print("nothing held")
	end
end

---@param transitions { string: string }
---@param startName string
---@param isAvailable fun(name: string): boolean
---@return string | nil
local function skipUnavailable(transitions, startName, isAvailable)
	-- Follows transitions from startName and returns the first item reached that is available.
	-- Returns nil if the chain ends, comes back to startName, or loops without reaching an available item.
	local seen = {[startName] = true}
	local name = transitions[startName]
	while name ~= nil and not seen[name] do
		if isAvailable(name) then return name end
		seen[name] = true
		name = transitions[name]
	end
	return nil
end


------------------------------------------------------------------------
-- The Variants HUD; see control/hud.lua.
------------------------------------------------------------------------

-- Which tables the HUD reads for a given held item, and whether they are Handmade ones. Always the non-looping tables, so short rings don't show the same item on both sides.
---@param player LuaPlayer
-- The third value is how the HUD should step from one item to the next, when that isn't simply a table lookup. The HUD shows what the hotkeys would
-- actually land on, so it applies the same skipping of missing and unresearched items as handleEvent does.
local function hudTablesFor(player)
	local arrangement = player.mod_settings["VariantHotkeys-arrangement"].value
	local hideLocked = player.hide_locked_prototypes_in_factoriopedia and player.mod_settings["VariantHotkeys-respect-hide-unresearched"].value
	local force = player.force
	local function isAvailable(name)
		return prototypes.item[name] ~= nil and (not hideLocked or force.is_visible{type = "item", name = name})
	end
	return function(itemName)
		if arrangement == "handmade" or (arrangement == "hybrid" and HandmadeModes.known[itemName]) then
			local tables = HandmadeModes.NON_LOOPING
			return tables, true, function(name, key)
				return tables[key] and skipUnavailable(tables[key], name, isAvailable)
			end
		end
		if hideLocked then
			-- As in handleEvent: arrange only what Factoriopedia still shows, plus the held item. One rebuild per redraw of the HUD.
			local unlocked = FactoriopediaModes.build(function(item)
				return item.name == itemName or force.is_visible{type = "item", name = item.name}
			end)
			return unlocked.NON_LOOPING, false
		end
		return FactoriopediaModes.NON_LOOPING, false
	end
end

Hud.tablesFor = hudTablesFor

-- Clicking an item in the quickbar HUD switches to it, like a hotkey press would.
Hud.onPick = function(player, itemName)
	if prototypes.item[itemName] == nil then return end
	local held = getPlayerHeldItem(player)
	local quality = nil
	if held ~= nil and player.mod_settings["VariantHotkeys-keep-held-quality"].value then quality = held.quality end
	switchToItemOrGhost(player, { name = itemName, quality = quality })
	Hud.show(player, hudTablesFor(player), nil)
end

------------------------------------------------------------------------
-- Handlers for the custom input events.
------------------------------------------------------------------------

---@param event EventData.CustomInputEvent
---@param transitionKey Key
local function handleEvent(event, transitionKey)
	---@cast event EventData.CustomInputEvent
	if event.player_index == nil then return end
	local player = game.get_player(event.player_index)
	if player == nil or not player.valid then return end

	local arrangement = player.mod_settings["VariantHotkeys-arrangement"].value
	local looping = player.mod_settings["VariantHotkeys-looping"].value
	if arrangement ~= "factoriopedia" and arrangement ~= "handmade" and arrangement ~= "hybrid" then
		log("Error: unknown player mode: " .. arrangement)
		return
	end
	local function tablesOf(modes)
		if looping then
			return modes.LOOPING
		else
			return modes.NON_LOOPING
		end
	end
	local hideLocked = player.hide_locked_prototypes_in_factoriopedia and player.mod_settings["VariantHotkeys-respect-hide-unresearched"].value
	local force = player.force

	local function handmadeTransitions(startItemName)
		-- Skip over items that can't be switched to. Missing items (e.g. Quality or Recycler disabled) are always skipped; locked ones only when Factoriopedia is hiding them.
		local function isAvailable(name)
			return prototypes.item[name] ~= nil and (not hideLocked or force.is_visible{type = "item", name = name})
		end
		return { [startItemName] = skipUnavailable(tablesOf(HandmadeModes)[transitionKey], startItemName, isAvailable) }
	end

	local function factoriopediaTransitions(startItemName)
		if hideLocked then
			-- Factoriopedia is hiding unresearched items for this player, so arrange only the items it still shows, plus the item we start from.
			-- This is rebuilt on every keypress rather than cached: what's unlocked can change without any event we could invalidate a cache on, and a stale cache on one machine would desync multiplayer.
			local unlocked = FactoriopediaModes.build(function(item)
				return item.name == startItemName or force.is_visible{type = "item", name = item.name}
			end)
			return tablesOf(unlocked)[transitionKey]
		else
			return tablesOf(FactoriopediaModes)[transitionKey]
		end
	end

	if arrangement == "handmade" then
		tryChangeItem(player, handmadeTransitions)
	elseif arrangement == "factoriopedia" then
		tryChangeItem(player, factoriopediaTransitions)
	else
		-- Hybrid: Handmade for the items it knows, Factoriopedia for everything else. An item Handmade knows but has no link for in this direction stays put.
		tryChangeItem(player, function(startItemName)
			if HandmadeModes.known[startItemName] then
				return handmadeTransitions(startItemName)
			else
				return factoriopediaTransitions(startItemName)
			end
		end)
	end
	-- Show the neighbours of whatever is now held.
	Hud.show(player, hudTablesFor(player), event)
end

---@diagnostic disable-next-line: param-type-mismatch
script.on_event("VariantHotkeys-up", function(event) handleEvent(event, "UP") end)
---@diagnostic disable-next-line: param-type-mismatch
script.on_event("VariantHotkeys-down", function(event) handleEvent(event, "DOWN") end)
---@diagnostic disable-next-line: param-type-mismatch
script.on_event("VariantHotkeys-left", function(event) handleEvent(event, "LEFT") end)
---@diagnostic disable-next-line: param-type-mismatch
script.on_event("VariantHotkeys-right", function(event) handleEvent(event, "RIGHT") end)
---@diagnostic disable-next-line: param-type-mismatch
script.on_event("VariantHotkeys-tab-left", function(event) handleEvent(event, "TAB_LEFT") end)
---@diagnostic disable-next-line: param-type-mismatch
script.on_event("VariantHotkeys-tab-right", function(event) handleEvent(event, "TAB_RIGHT") end)

-- TODO maybe add API for other mods to add their own rules to the transition tables.