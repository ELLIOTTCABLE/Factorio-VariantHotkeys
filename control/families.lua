-- This file turns a list of item families into the transition tables used by the Handmade arrangement.
--
-- A FAMILY is a set of VARIANTS side by side, and each variant is a run of TIERS (items), low tier first.
-- For example, the family "belts" has the variants transport belt, underground belt and splitter, and each of
-- those has the tiers yellow, red, blue and green. The tier keys (UP/DOWN) move within a variant, and the variant
-- keys (LEFT/RIGHT) move between the variants of a family, staying at the same tier.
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

-- Resolves a variant written as a list of items.
local function resolveLiteral(spec)
	local first, anchorPos
	for pos = 1, #spec do
		if spec[pos] then
			first = first or pos
			if spec[pos] == spec.anchor then anchorPos = pos end
		end
	end
	if spec.anchor ~= nil and anchorPos == nil then
		log("VariantHotkeys: anchor " .. tostring(spec.anchor) .. " is not in its variant, using the first item instead.")
	end
	return fromList(spec, anchorPos or first or 1)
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
-- Making the links.
------------------------------------------------------------------------

---@param specs Family[]
---@return { LOOPING: TransitionTable, NON_LOOPING: TransitionTable, known: { [string]: true } }
local function evaluate(specs)
	local LOOPING = { UP = {}, DOWN = {}, LEFT = {}, RIGHT = {} }
	-- The links that close each ring, so they can be left out when not looping.
	local wraps = {} ---@type { dir: string, from: string, to: string }[]
	local function set(dir, from, to, isWrap)
		LOOPING[dir][from] = to
		if isWrap then wraps[#wraps+1] = { dir = dir, from = from, to = to } end
	end

	for _, spec in ipairs(specs) do
		-- Only variants with items take part.
		local variants = {}
		for _, variantSpec in ipairs(spec.variants) do
			local variant = resolveLiteral(variantSpec)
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
		for _, link in ipairs(spec.links or {}) do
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