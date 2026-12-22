-- This file turns a list of item families into the transition tables used by the Handmade arrangement.
--
-- A FAMILY is a set of VARIANTS side by side, and each variant is a run of TIERS (items), low tier first.
-- For example, the family "belts" has the variants transport belt, underground belt and splitter, and each of
-- those has the tiers yellow, red, blue and green. The tier keys (UP/DOWN) move within a variant, and the variant
-- keys (LEFT/RIGHT) move between the variants of a family, staying at the same tier.
--
-- To some extent, the naming is arbitrary: try to match the vanilla/'Handmade' -- arrangements to maintain player
-- expectations, but you'll have to decide for your own mod's purposes which two dimensions make the most sense to
-- aiding a player in their navigation. (Prioritize items/buildings/chains that will need frequent, dynamic switching
-- - a belt is more useful than an assembler, for instance, as many players will only ever use the highest tier of
-- assembler they currently have available, but dynamically use the appropriate belt/inserter for the job.)
--
-- A family is written like this:
--
--	{
--		id = "belts",                -- A unique name for the family.
--		variants = {                 -- Left to right. May be empty.
--			{ "transport-belt", "fast-transport-belt", "express-transport-belt", "turbo-transport-belt" },
--			{ "underground-belt", "fast-underground-belt", "express-underground-belt", "turbo-underground-belt" },
--			{ "splitter", "fast-splitter", "express-splitter", "turbo-splitter" },
--		},
--		links = {                    -- Optional one-way links, applied after the variants.
--			{ from = "splitter", dir = "DOWN", to = "iron-gear-wheel" },
--		},
--	}
--
-- A variant lists its items low tier first. `false` in the list is an empty slot: it takes up a tier, but has no
-- item. A variant may also name its anchor, e.g. `anchor = "fast-transport-belt"`; otherwise the anchor is its
-- first item. Each item's tier is counted from the anchor: the anchor is tier 0, the item above it tier 1, the
-- item below it tier -1. Variants in a family are lined up by tier, so their anchors sit level with each other.
-- Items that are not in the game (e.g. Space Age items without Space Age) are left out as empty slots.
--
-- Instead of listing its items, a variant can ask the mod to find them when the game loads. These keys start
-- with `from_`:
--	{ from_upgrade_chain_for = "transport-belt" }   -- The item's upgrade chain, following each entity's next_upgrade
--	                                                -- both ways. The named item is the anchor.
--	{ from_module_category = "speed" }              -- All modules of that category, by module tier. The first is the anchor.
--	{ from_item_filter = { { filter = "type", type = "repair-tool" } } }
--	                                                -- All items matching an ItemPrototypeFilter array, by item order.
--	                                                -- The first is the anchor.
-- Hidden items are left out of all three. Any of them may also name an `anchor`. So a modded belt that upgrades
-- into the yellow belt shows up below it, and a modded fifth tier shows up above turbo, without being listed.
--
-- From each family the following links are made:
-- 1. Within each variant, UP goes to the next item above and DOWN to the next item below, skipping empty slots.
--    If a variant has two or more items, UP from the top goes round to the bottom and DOWN from the bottom to the
--    top. These links that close the ring are "wraps".
-- 2. If the family has two or more variants (with any items), RIGHT goes to the next variant and LEFT to the
--    previous one, at the same tier. If that variant has nothing at that tier, it goes to its nearest item
--    toward tier 0 instead (or, if there is none that way, its nearest item at all). RIGHT from the last variant
--    to the first, and LEFT from the first to the last, are wraps.
-- 3. Then each of `links` is set, in order. These are never wraps.
--
-- Families are read in order, and a later link from the same item in the same direction replaces an earlier
-- one. When the player turns looping off, the wraps are left out, unless a later link replaced them.
--
-- Other mods can change the families with a mod-data prototype whose data_type is "VariantHotkeys.families".
-- These are applied in order of prototype name, after the built-in families are resolved and before links are made.
-- Its data may hold `replace` (done first) and `add`:
-- - `replace = { [familyId] = { variants = {...}, links = {...} } }` replaces the family with that id, keeping its
--   place in the order. If there is no family with that id, the new one is added at the end. A replacement that
--   has no items or links in this game is ignored.
-- - `add = { { beside = "<item>", variant = <variant> }, ... }` adds a variant at the right end of the last family
--   that has that item, lined up so the new variant's anchor is level with that item.
-- Anything malformed is logged and skipped. Some examples, in data-final-fixes or earlier:
--
--	-- Loaders as a fourth variant of belts, each tier level with the belt of the same speed.
--	data:extend{ { type = "mod-data", name = "my-mod-loaders", data_type = "VariantHotkeys.families", data = {
--		add = { { beside = "transport-belt", variant = { "loader", "fast-loader", "express-loader", "turbo-loader" } } },
--	} } }
--
--	-- Or beside inserters instead, with the yellow loader level with the yellow inserter.
--		add = { { beside = "inserter", variant = { "loader", "fast-loader", "express-loader", "turbo-loader" } } },
--
--	-- Another tier of inserters above stack inserters, with a long-handed one level with it. The `false` slots keep
--	-- the long-handed inserter level with the fast inserter, the anchor of the first variant.
--		replace = { inserters = { variants = {
--			{ "burner-inserter", "inserter", "fast-inserter", "bulk-inserter", "stack-inserter", "superior-inserter", anchor = "fast-inserter" },
--			{ "long-handed-inserter", false, false, "superior-long-inserter" },
--		} } },

local DIRECTIONS = { "UP", "DOWN", "LEFT", "RIGHT" }

------------------------------------------------------------------------
-- Resolving variants to their items by tier.
------------------------------------------------------------------------

-- A resolved variant is { tiers = { [tier] = itemName }, lo = lowestTier, hi = highestTier }; lo and hi are nil if it has no items.

-- Makes a resolved variant from a list of item names (or false for empty slots), with the anchor at position anchorPos.
local function fromList(list, anchorPos)
	local resolved = { tiers = {} }
	for pos = 1, #list do
		local item = list[pos]
		if item then
			local tier = pos - anchorPos
			resolved.tiers[tier] = item
			if resolved.lo == nil or tier < resolved.lo then resolved.lo = tier end
			if resolved.hi == nil or tier > resolved.hi then resolved.hi = tier end
		end
	end
	return resolved
end

-- Resolves a variant written as a list of items. Items not in the game become empty slots, so the others keep their tiers.
local function resolveLiteral(spec)
	local list, first, anchorPos = {}, nil, nil
	for pos = 1, #spec do
		list[pos] = spec[pos] and prototypes.item[spec[pos]] ~= nil and spec[pos]
		if spec[pos] then
			first = first or pos
			if spec[pos] == spec.anchor then anchorPos = pos end
		end
	end
	if spec.anchor ~= nil and anchorPos == nil then
		log("VariantHotkeys: anchor " .. tostring(spec.anchor) .. " is not in its variant, using the first item instead.")
	end
	return fromList(list, anchorPos or first or 1)
end

-- Whether item a sorts before item b, by order and then name.
local function sortsBefore(a, b)
	if a.order ~= b.order then return a.order < b.order end
	return a.name < b.name
end

-- The name of the item that places this entity, if any.
local function itemFor(entity)
	local items = entity.items_to_place_this
	return items and items[1] and items[1].name
end

-- For each entity name, the entity that upgrades into it. Built the first time it's needed.
local upgradesInto = nil ---@type { [string]: LuaEntityPrototype }?
local function lowerEntity(entity)
	if upgradesInto == nil then
		upgradesInto = {}
		for _, lower in pairs(prototypes.entity) do
			local upper = lower.next_upgrade
			local lowerItem = upper and itemFor(lower)
			if lowerItem and prototypes.item[lowerItem] then
				-- If several entities upgrade into the same one, take the one whose item sorts first.
				local current = upgradesInto[upper.name]
				if current == nil or sortsBefore(prototypes.item[lowerItem], prototypes.item[itemFor(current)]) then
					upgradesInto[upper.name] = lower
				end
			end
		end
	end
	return upgradesInto[entity.name]
end

-- The upgrade chain through an item, low first, and the position of that item in it.
local function upgradeChain(seed)
	if prototypes.item[seed] == nil then return {}, 1 end
	local visited = { [seed] = true }
	-- Steps from an item's entity to the item of the entity given by step, if that item can be used.
	local function follow(name, step)
		local entity = prototypes.item[name].place_result
		local other = entity and step(entity)
		local otherName = other and itemFor(other)
		local item = otherName and prototypes.item[otherName]
		if item == nil or item.hidden or visited[otherName] then return nil end
		visited[otherName] = true
		return otherName
	end
	local above, below = {}, {}
	local name = follow(seed, function(entity) return entity.next_upgrade end)
	while name do
		above[#above+1] = name
		name = follow(name, function(entity) return entity.next_upgrade end)
	end
	name = follow(seed, lowerEntity)
	while name do
		below[#below+1] = name
		name = follow(name, lowerEntity)
	end
	local list = {}
	for i = #below, 1, -1 do list[#list+1] = below[i] end
	list[#list+1] = seed
	for _, n in ipairs(above) do list[#list+1] = n end
	return list, #below + 1
end

-- All modules of a category, by tier and then name.
local function modulesIn(category)
	local modules = {}
	for _, item in pairs(prototypes.get_item_filtered{ { filter = "type", type = "module" } }) do
		if item.category == category and not item.hidden then modules[#modules+1] = item end
	end
	table.sort(modules, function(a, b)
		if (a.tier or 0) ~= (b.tier or 0) then return (a.tier or 0) < (b.tier or 0) end
		return a.name < b.name
	end)
	local list = {}
	for i, item in ipairs(modules) do list[i] = item.name end
	return list
end

-- All items matching a filter, by order and then name.
local function itemsMatching(filter)
	local ok, found = pcall(prototypes.get_item_filtered, filter)
	if not ok then
		log("VariantHotkeys: skipping a variant with an item filter the game rejected: " .. tostring(found))
		return {}
	end
	local items = {}
	for _, item in pairs(found) do
		if not item.hidden then items[#items+1] = item end
	end
	table.sort(items, sortsBefore)
	local list = {}
	for i, item in ipairs(items) do list[i] = item.name end
	return list
end

-- Resolves any variant spec.
local function resolveVariant(spec)
	local list, anchorPos
	if spec.from_upgrade_chain_for ~= nil then
		list, anchorPos = upgradeChain(spec.from_upgrade_chain_for)
	elseif spec.from_module_category ~= nil then
		list, anchorPos = modulesIn(spec.from_module_category), 1
	elseif spec.from_item_filter ~= nil then
		list, anchorPos = itemsMatching(spec.from_item_filter), 1
	else
		return resolveLiteral(spec)
	end
	if spec.anchor ~= nil then
		local found
		for pos, name in ipairs(list) do
			if name == spec.anchor then found = pos end
		end
		if found then
			anchorPos = found
		elseif #list > 0 then
			log("VariantHotkeys: anchor " .. tostring(spec.anchor) .. " is not in its variant, using the default anchor instead.")
		end
	end
	return fromList(list, anchorPos)
end

-- Finds the item in a resolved variant to move to sideways from tier t.
local function targetIn(variant, t)
	if variant.tiers[t] then return variant.tiers[t] end
	-- The nearest tiers with an item below and above t.
	local below, above
	for tier = t - 1, variant.lo, -1 do
		if variant.tiers[tier] then below = tier break end
	end
	for tier = t + 1, variant.hi do
		if variant.tiers[tier] then above = tier break end
	end
	-- Prefer the side toward tier 0. From tier 0 itself, take the nearer one, or the lower if they're as near.
	local pick
	if t > 0 then
		pick = below or above
	elseif t < 0 then
		pick = above or below
	elseif below and above then
		pick = (t - below <= above - t) and below or above
	else
		pick = below or above
	end
	return variant.tiers[pick]
end

------------------------------------------------------------------------
-- Checking and preparing families. Other mods' data is untrusted, so anything malformed is logged and skipped.
------------------------------------------------------------------------

local IS_DIRECTION = { UP = true, DOWN = true, LEFT = true, RIGHT = true }
local VARIANT_KEYS = { anchor = "string", from_upgrade_chain_for = "string", from_module_category = "string", from_item_filter = "table" }

-- Returns nil if the variant spec is well-formed, otherwise what's wrong with it.
local function variantProblem(spec)
	if type(spec) ~= "table" then return "it is not a table" end
	for key, value in pairs(spec) do
		if type(key) == "number" then
			if key ~= math.floor(key) or key < 1 or key > #spec then return "it has a gap or a non-whole index" end
			if type(value) ~= "string" and value ~= false then return "entry " .. key .. " is not an item name or false" end
		elseif VARIANT_KEYS[key] == nil then
			return "it has an unknown key " .. tostring(key)
		elseif type(value) ~= VARIANT_KEYS[key] then
			return key .. " should be a " .. VARIANT_KEYS[key]
		end
	end
end

-- Resolves a family spec's variants and checks its links. Returns nil if the spec is not usable at all.
local function prepareFamily(id, spec, source)
	if type(spec) ~= "table" or type(spec.variants) ~= "table" or (spec.links ~= nil and type(spec.links) ~= "table") then
		log("VariantHotkeys: skipping family " .. tostring(id) .. " from " .. source .. ": it needs a variants list and an optional links list.")
		return nil
	end
	local family = { id = id, variants = {}, links = {} }
	for i, variantSpec in ipairs(spec.variants) do
		local problem = variantProblem(variantSpec)
		if problem then
			log("VariantHotkeys: skipping variant " .. i .. " of family " .. tostring(id) .. " from " .. source .. ": " .. problem .. ".")
		else
			family.variants[#family.variants+1] = resolveVariant(variantSpec)
		end
	end
	for i, link in ipairs(spec.links or {}) do
		if type(link) ~= "table" or type(link.from) ~= "string" or type(link.to) ~= "string" or not IS_DIRECTION[link.dir] then
			log("VariantHotkeys: skipping link " .. i .. " of family " .. tostring(id) .. " from " .. source .. ": it needs from, to, and dir as one of UP, DOWN, LEFT, RIGHT.")
		else
			family.links[#family.links+1] = link
		end
	end
	return family
end

-- Finds the last family with this item in one of its variants, and the item's tier there.
local function findItem(families, name)
	for i = #families, 1, -1 do
		for _, variant in ipairs(families[i].variants) do
			for tier, item in pairs(variant.tiers) do
				if item == name then return families[i], tier end
			end
		end
	end
end

-- Applies one mod-data prototype's contribution to the list of families.
local function applyContribution(families, data, source)
	if type(data) ~= "table" then
		log("VariantHotkeys: skipping " .. source .. ": its data is not a table.")
		return
	end
	if data.replace ~= nil and type(data.replace) ~= "table" then
		log("VariantHotkeys: skipping replace in " .. source .. ": it is not a table.")
	elseif data.replace ~= nil then
		-- Go through the families in a fixed order, so that new ones are appended the same way on every machine.
		local ids = {}
		for id in pairs(data.replace) do
			if type(id) == "string" then
				ids[#ids+1] = id
			else
				log("VariantHotkeys: skipping a family in " .. source .. ": its id is not a string.")
			end
		end
		table.sort(ids)
		for _, id in ipairs(ids) do
			local family = prepareFamily(id, data.replace[id], source)
			-- A replacement with nothing left in it (e.g. every item filter rejected) would only wipe out the family it replaces.
			local hasItems = family ~= nil and #family.links > 0
			for _, variant in ipairs(family and family.variants or {}) do
				hasItems = hasItems or variant.lo ~= nil
			end
			if family and not hasItems then
				log("VariantHotkeys: ignoring family " .. id .. " from " .. source .. ": it has no items or links in this game.")
			elseif family then
				local index = #families + 1
				for i, existing in ipairs(families) do
					if existing.id == id then index = i end
				end
				families[index] = family
			end
		end
	end
	if data.add ~= nil and type(data.add) ~= "table" then
		log("VariantHotkeys: skipping add in " .. source .. ": it is not a list.")
	elseif data.add ~= nil then
		for i, entry in ipairs(data.add) do
			local problem = type(entry) ~= "table" and "it is not a table"
				or type(entry.beside) ~= "string" and "beside is not an item name"
				or variantProblem(entry.variant)
			local family, tier
			if not problem then
				family, tier = findItem(families, entry.beside)
				if family == nil then problem = entry.beside .. " is not in any family" end
			end
			if problem then
				log("VariantHotkeys: skipping add " .. i .. " in " .. source .. ": " .. problem .. ".")
			else
				-- Line the new variant's anchor up with the item it goes beside.
				local variant = resolveVariant(entry.variant)
				local shifted = { tiers = {}, lo = variant.lo and variant.lo + tier, hi = variant.hi and variant.hi + tier }
				for t, item in pairs(variant.tiers) do
					shifted.tiers[t + tier] = item
				end
				family.variants[#family.variants+1] = shifted
			end
		end
	end
end

-- Applies every contribution from other mods, in order of prototype name.
local function applyContributions(families)
	if prototypes.mod_data == nil then return end
	local names = {}
	for name, modData in pairs(prototypes.mod_data) do
		if modData.data_type == "VariantHotkeys.families" then names[#names+1] = name end
	end
	table.sort(names)
	for _, name in ipairs(names) do
		applyContribution(families, prototypes.mod_data[name].data, "mod-data " .. name)
	end
end

------------------------------------------------------------------------
-- Making the links.
------------------------------------------------------------------------

---@param specs Family[]
---@return { LOOPING: TransitionTable, NON_LOOPING: TransitionTable, known: { [string]: true } }
local function evaluate(specs)
	-- Resolve every variant first, since contributions from other mods are placed by the tiers of items already there.
	local families = {}
	for _, spec in ipairs(specs) do
		families[#families+1] = prepareFamily(spec.id, spec, "the built-in list")
	end
	applyContributions(families)

	local LOOPING = { UP = {}, DOWN = {}, LEFT = {}, RIGHT = {} }
	-- The links that close each ring, so they can be left out when not looping.
	local wraps = {} ---@type { dir: string, from: string, to: string }[]
	local function set(dir, from, to, isWrap)
		LOOPING[dir][from] = to
		if isWrap then wraps[#wraps+1] = { dir = dir, from = from, to = to } end
	end

	for _, family in ipairs(families) do
		-- Only variants with items take part.
		local variants = {}
		for _, variant in ipairs(family.variants) do
			if variant.lo ~= nil then variants[#variants+1] = variant end
		end

		-- Tier links, within each variant.
		for _, variant in ipairs(variants) do
			local run = {}
			for t = variant.lo, variant.hi do
				if variant.tiers[t] then run[#run+1] = variant.tiers[t] end
			end
			for i = 1, #run - 1 do
				set("UP", run[i], run[i+1])
				set("DOWN", run[i+1], run[i])
			end
			if #run >= 2 then
				set("UP", run[#run], run[1], true)
				set("DOWN", run[1], run[#run], true)
			end
		end

		-- Variant links, across the variants at the same tier.
		local n = #variants
		if n >= 2 then
			for i, variant in ipairs(variants) do
				local right = variants[i % n + 1]
				local left = variants[(i - 2) % n + 1]
				for t = variant.lo, variant.hi do
					local item = variant.tiers[t]
					if item then
						set("RIGHT", item, targetIn(right, t), i == n)
						set("LEFT", item, targetIn(left, t), i == 1)
					end
				end
			end
		end

		-- Explicit links.
		for _, link in ipairs(family.links) do
			set(link.dir, link.from, link.to)
		end
	end

	-- Make the non-looping tables, by removing the links that close each ring.
	local NON_LOOPING = {}
	for _, dir in ipairs(DIRECTIONS) do
		local copy = {}
		for first, second in pairs(LOOPING[dir]) do
			copy[first] = second
		end
		NON_LOOPING[dir] = copy
	end
	for _, wrap in ipairs(wraps) do
		-- Only remove it if it's still there; links replaced by a later family are not wraps any more.
		if LOOPING[wrap.dir][wrap.from] == wrap.to then
			NON_LOOPING[wrap.dir][wrap.from] = nil
		end
	end

	-- Every item that any link starts or ends at.
	local known = {}
	for _, dir in ipairs(DIRECTIONS) do
		for first, second in pairs(LOOPING[dir]) do
			known[first] = true
			known[second] = true
		end
	end

	LOOPING.TAB_LEFT = {}
	LOOPING.TAB_RIGHT = {}
	NON_LOOPING.TAB_LEFT = {}
	NON_LOOPING.TAB_RIGHT = {}
	return { LOOPING = LOOPING, NON_LOOPING = NON_LOOPING, known = known }
end

return evaluate
