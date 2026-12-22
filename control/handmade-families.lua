-- This file lists the families of the "handmade arrangement", in order. See control/families.lua for the format.
-- Order matters: where two families link from the same item in the same direction, the later one wins.

-- A family with a single variant: the items are its tiers, low first.
local function tiers(id, items, links)
	return { id = id, variants = { items }, links = links }
end

-- A family where each item is a variant of its own, left to right.
local function row(id, items, links)
	local variants = {}
	for i, item in ipairs(items) do
		variants[i] = { item }
	end
	return { id = id, variants = variants, links = links }
end

---@type Family[]
return {
	-- Belts, splitters, undergrounds.
	{ id = "belts", variants = {
		{ "transport-belt", "fast-transport-belt", "express-transport-belt", "turbo-transport-belt" },
		{ "underground-belt", "fast-underground-belt", "express-underground-belt", "turbo-underground-belt" },
		{ "splitter", "fast-splitter", "express-splitter", "turbo-splitter" },
	} },

	-- Circuits
	tiers("circuits", { "electronic-circuit", "advanced-circuit", "processing-unit", "quantum-processor" }),

	-- Rocket parts
	row("rocket-parts", { "low-density-structure", "rocket-fuel", "processing-unit" }, {
		{ from = "low-density-structure", dir = "DOWN", to = "steel-plate" },
	}),

	-- Power poles
	tiers("poles", { "small-electric-pole", "medium-electric-pole", "big-electric-pole", "substation" }, {
		{ from = "small-electric-pole", dir = "RIGHT", to = "substation" },
		{ from = "small-electric-pole", dir = "LEFT", to = "substation" },
		{ from = "medium-electric-pole", dir = "RIGHT", to = "substation" },
		{ from = "medium-electric-pole", dir = "LEFT", to = "substation" },
	}),
	row("big-poles", { "substation", "big-electric-pole" }),

	-- Chests and logistic chests
	tiers("chests", { "wooden-chest", "iron-chest", "steel-chest" }, {
		{ from = "wooden-chest", dir = "RIGHT", to = "passive-provider-chest" },
		{ from = "iron-chest", dir = "RIGHT", to = "passive-provider-chest" },
		{ from = "steel-chest", dir = "RIGHT", to = "passive-provider-chest" },
		{ from = "steel-chest", dir = "UP", to = "passive-provider-chest" },
	}),
	row("logistic-chests", { "active-provider-chest", "passive-provider-chest", "storage-chest", "buffer-chest", "requester-chest" }, {
		{ from = "active-provider-chest", dir = "DOWN", to = "steel-chest" },
		{ from = "passive-provider-chest", dir = "DOWN", to = "steel-chest" },
		{ from = "storage-chest", dir = "DOWN", to = "steel-chest" },
		{ from = "buffer-chest", dir = "DOWN", to = "steel-chest" },
		{ from = "requester-chest", dir = "DOWN", to = "steel-chest" },
		{ from = "passive-provider-chest", dir = "UP", to = "active-provider-chest" },
		{ from = "active-provider-chest", dir = "UP", to = "steel-chest" },
	}),

	-- Fluids
	row("pumps", { "storage-tank", "pump", "offshore-pump" }),
	row("pipes", { "pipe", "pipe-to-ground" }),
	tiers("pipe-tank", { "pipe", "storage-tank" }),
	tiers("pipe-to-ground-pump", { "pipe-to-ground", "pump" }),

	-- Trains
	row("trains", { "locomotive", "cargo-wagon", "fluid-wagon" }),
	row("signals", { "rail-signal", "rail-chain-signal" }, {
		{ from = "rail-signal", dir = "UP", to = "train-stop" },
		{ from = "rail-chain-signal", dir = "UP", to = "train-stop" },
		{ from = "train-stop", dir = "DOWN", to = "rail-signal" },
	}),
	row("rails", { "rail", "rail-ramp", "rail-support" }),
	tiers("rail-tiers", { "rail", "rail-support", "locomotive" }, {
		{ from = "cargo-wagon", dir = "DOWN", to = "rail-support" },
		{ from = "fluid-wagon", dir = "DOWN", to = "rail-support" },
	}),

	-- Inserters
	tiers("inserters", { "burner-inserter", "inserter", "fast-inserter", "bulk-inserter", "stack-inserter" }, {
		{ from = "burner-inserter", dir = "RIGHT", to = "long-handed-inserter" },
		{ from = "burner-inserter", dir = "LEFT", to = "long-handed-inserter" },
		{ from = "inserter", dir = "RIGHT", to = "long-handed-inserter" },
		{ from = "inserter", dir = "LEFT", to = "long-handed-inserter" },
		{ from = "fast-inserter", dir = "RIGHT", to = "long-handed-inserter" },
		{ from = "fast-inserter", dir = "LEFT", to = "long-handed-inserter" },
		{ from = "bulk-inserter", dir = "RIGHT", to = "long-handed-inserter" },
		{ from = "bulk-inserter", dir = "LEFT", to = "long-handed-inserter" },
		{ from = "stack-inserter", dir = "RIGHT", to = "long-handed-inserter" },
		{ from = "stack-inserter", dir = "LEFT", to = "long-handed-inserter" },
		{ from = "long-handed-inserter", dir = "RIGHT", to = "fast-inserter" },
		{ from = "long-handed-inserter", dir = "LEFT", to = "fast-inserter" },
	}),

	-- Power
	row("steam", { "boiler", "steam-engine" }),
	row("nuclear-steam", { "heat-pipe", "heat-exchanger", "steam-turbine" }),

	-- Labs
	tiers("labs", { "lab", "biolab" }),
	row("labs-side", { "lab", "biolab" }),

	-- Drills, furnaces, assemblers
	{ id = "machines", variants = {
		{ "burner-mining-drill", "electric-mining-drill", "big-mining-drill" },
		{ "stone-furnace", "steel-furnace", "electric-furnace" },
		{ "assembling-machine-1", "assembling-machine-2", "assembling-machine-3" },
	} },
	row("planet-machines", { "assembling-machine-3", "foundry", "biochamber", "electromagnetic-plant", "cryogenic-plant" }, {
		{ from = "foundry", dir = "DOWN", to = "electric-furnace" },
		{ from = "assembling-machine-3", dir = "LEFT", to = "electric-furnace" },
	}),
	row("oil", { "chemical-plant", "oil-refinery" }),
	tiers("chemical-plants", { "chemical-plant", "biochamber", "cryogenic-plant" }),

	-- Stone and concrete
	tiers("stone", { "stone", "stone-brick", "concrete", "refined-concrete" }),
	row("concrete", { "concrete", "hazard-concrete" }),
	row("refined-concrete", { "refined-concrete", "refined-hazard-concrete" }),
	tiers("hazard-concrete", { "hazard-concrete", "refined-hazard-concrete" }),

	row("explosives", { "explosives", "cliff-explosives" }),

	-- Gleba
	{ id = "soil", variants = {
		{ "artificial-yumako-soil", "overgrowth-yumako-soil" },
		{ "artificial-jellynut-soil", "overgrowth-jellynut-soil" },
	} },
	{ id = "gleba", variants = {
		{ "yumako-seed", "yumako", "yumako-mash" },
		{ "jellynut-seed", "jellynut", "jelly" },
		{ "spoilage", "bioflux", "nutrients" },
	} },

	tiers("vehicles", { "car", "tank", "spidertron" }),

	-- Raw resources and plates
	tiers("copper", { "copper-ore", "copper-plate", "copper-cable" }),
	tiers("iron", { "iron-ore", "iron-plate", "steel-plate" }),
	row("steel-tungsten", { "steel-plate", "tungsten-plate" }),
	tiers("tungsten", { "tungsten-ore", "tungsten-carbide", "tungsten-plate" }),
	row("vulcanus-ores", { "tungsten-ore", "calcite" }),
	tiers("carbon", { "coal", "carbon", "carbon-fiber" }),
	row("fuels", { "wood", "coal", "solid-fuel" }),
	row("ores", { "iron-ore", "copper-ore" }),
	row("bacteria", { "iron-bacteria", "copper-bacteria" }, {
		{ from = "iron-bacteria", dir = "UP", to = "iron-ore" },
		{ from = "copper-bacteria", dir = "UP", to = "copper-ore" },
	}),
	row("plates", { "iron-plate", "copper-plate" }),
	row("intermediates", { "iron-gear-wheel", "iron-stick", "copper-cable" }, {
		{ from = "iron-stick", dir = "DOWN", to = "iron-plate" },
	}),
	tiers("holmium", { "holmium-ore", "holmium-plate" }),
	row("scrap", { "scrap", "holmium-ore" }),
	tiers("recycling", { "scrap", "recycler" }),
	tiers("lithium", { "lithium", "lithium-plate" }),

	-- Science
	tiers("science", { "automation-science-pack", "logistic-science-pack", "military-science-pack", "chemical-science-pack", "production-science-pack", "utility-science-pack", "space-science-pack", "metallurgic-science-pack", "agricultural-science-pack", "electromagnetic-science-pack", "cryogenic-science-pack", "promethium-science-pack" }),
	row("planet-science", { "metallurgic-science-pack", "agricultural-science-pack", "electromagnetic-science-pack" }),

	tiers("rocket-fuels", { "solid-fuel", "rocket-fuel", "nuclear-fuel" }, {
		{ from = "nuclear-fuel", dir = "LEFT", to = "uranium-fuel-cell" },
		{ from = "nuclear-fuel", dir = "RIGHT", to = "uranium-fuel-cell" },
	}),

	row("solar", { "solar-panel", "accumulator" }),

	-- Uranium
	tiers("uranium", { "uranium-ore", "uranium-235", "uranium-fuel-cell", "fusion-power-cell" }, {
		{ from = "depleted-uranium-fuel-cell", dir = "DOWN", to = "uranium-238" },
		{ from = "uranium-238", dir = "UP", to = "depleted-uranium-fuel-cell" },
		{ from = "uranium-238", dir = "DOWN", to = "uranium-ore" },
		{ from = "depleted-uranium-fuel-cell", dir = "UP", to = "fusion-power-cell" },
	}),
	row("fuel-cells", { "uranium-fuel-cell", "depleted-uranium-fuel-cell" }),
	row("uranium-isotopes", { "uranium-235", "uranium-238" }),

	-- Space
	row("asteroids", { "metallic-asteroid-chunk", "carbonic-asteroid-chunk", "oxide-asteroid-chunk", "promethium-asteroid-chunk" }, {
		{ from = "metallic-asteroid-chunk", dir = "UP", to = "iron-ore" },
		{ from = "metallic-asteroid-chunk", dir = "DOWN", to = "iron-ore" },
		{ from = "carbonic-asteroid-chunk", dir = "UP", to = "carbon" },
		{ from = "carbonic-asteroid-chunk", dir = "DOWN", to = "carbon" },
		{ from = "oxide-asteroid-chunk", dir = "UP", to = "ice" },
		{ from = "oxide-asteroid-chunk", dir = "DOWN", to = "ice" },
	}),
	row("asteroid-processing", { "asteroid-collector", "crusher" }),

	-- Engines and robots
	tiers("engines", { "iron-gear-wheel", "engine-unit", "electric-engine-unit" }, {
		{ from = "iron-gear-wheel", dir = "DOWN", to = "iron-plate" },
	}),
	row("engines-side", { "engine-unit", "electric-engine-unit", "flying-robot-frame" }),
	tiers("robots", { "flying-robot-frame", "logistic-robot", "roboport" }),
	row("roboport-radar", { "roboport", "radar" }, {
		{ from = "construction-robot", dir = "UP", to = "roboport" },
		{ from = "construction-robot", dir = "DOWN", to = "flying-robot-frame" },
	}),
	row("robots-side", { "logistic-robot", "construction-robot" }),

	-- Chemicals
	row("chemicals", { "plastic-bar", "sulfur", "battery" }, {
		{ from = "plastic-bar", dir = "DOWN", to = "coal" },
		{ from = "plastic-bar", dir = "UP", to = "advanced-circuit" },
	}),
	tiers("sulfur", { "sulfur", "explosives" }),

	row("superconductors", { "superconductor", "supercapacitor" }),
	tiers("superconductor-tiers", { "superconductor", "supercapacitor" }),

	row("eggs", { "pentapod-egg", "biter-egg" }),

	-- Circuit network
	row("wires", { "red-wire", "green-wire", "copper-wire" }),
	-- Combinators are in the order they're in in the crafting menu.
	row("combinators", { "arithmetic-combinator", "decider-combinator", "selector-combinator", "constant-combinator", "power-switch", "programmable-speaker", "display-panel", "small-lamp" }, {
		{ from = "arithmetic-combinator", dir = "DOWN", to = "red-wire" },
		{ from = "decider-combinator", dir = "DOWN", to = "red-wire" },
		{ from = "selector-combinator", dir = "DOWN", to = "red-wire" },
		{ from = "constant-combinator", dir = "DOWN", to = "red-wire" },
		{ from = "power-switch", dir = "DOWN", to = "red-wire" },
		{ from = "programmable-speaker", dir = "DOWN", to = "red-wire" },
		{ from = "display-panel", dir = "DOWN", to = "red-wire" },
		{ from = "small-lamp", dir = "DOWN", to = "red-wire" },
		{ from = "red-wire", dir = "UP", to = "constant-combinator" },
		{ from = "green-wire", dir = "UP", to = "constant-combinator" },
		{ from = "small-lamp", dir = "UP", to = "constant-combinator" },
		{ from = "constant-combinator", dir = "UP", to = "arithmetic-combinator" },
		{ from = "arithmetic-combinator", dir = "UP", to = "decider-combinator" },
		{ from = "decider-combinator", dir = "UP", to = "selector-combinator" },
		{ from = "selector-combinator", dir = "UP", to = "display-panel" },
		{ from = "display-panel", dir = "UP", to = "small-lamp" },
		{ from = "power-switch", dir = "DOWN", to = "copper-wire" },
		{ from = "copper-wire", dir = "UP", to = "power-switch" },
	}),

	tiers("lightning", { "lightning-rod", "lightning-collector" }),

	-- Modules
	{ id = "modules", variants = {
		{ "speed-module", "speed-module-2", "speed-module-3" },
		{ "efficiency-module", "efficiency-module-2", "efficiency-module-3" },
		{ "productivity-module", "productivity-module-2", "productivity-module-3" },
		{ "quality-module", "quality-module-2", "quality-module-3" },
	} },

	-- Combat
	{ id = "guns", variants = {
		{ "pistol", "submachine-gun" },
		{ "shotgun", "combat-shotgun" },
	} },
	tiers("shotgun-shells", { "shotgun-shell", "piercing-shotgun-shell" }),
	{ id = "cannon-shells", variants = {
		{ "cannon-shell", "uranium-cannon-shell" },
		{ "explosive-cannon-shell", "explosive-uranium-cannon-shell" },
	} },
	tiers("grenades", { "grenade", "cluster-grenade" }),
	row("capsules", { "slowdown-capsule", "poison-capsule" }),
	tiers("combat-robots", { "defender-capsule", "distractor-capsule", "destroyer-capsule" }),
	tiers("armor", { "light-armor", "heavy-armor", "modular-armor", "power-armor", "power-armor-mk2", "mech-armor" }),
	tiers("reactor-equipment", { "fission-reactor-equipment", "fusion-reactor-equipment" }),
	tiers("battery-equipment", { "battery-equipment", "battery-mk2-equipment", "battery-mk3-equipment" }),
	tiers("roboport-equipment", { "personal-roboport-equipment", "personal-roboport-mk2-equipment" }),
	tiers("shield-equipment", { "energy-shield-equipment", "energy-shield-mk2-equipment" }),

	row("walls", { "stone-wall", "gate" }),

	tiers("landfill", { "landfill", "foundation" }),
	row("landfill-side", { "landfill", "foundation" }),

	row("fusion", { "fusion-reactor", "fusion-generator", "fusion-power-cell" }),

	row("spidertron", { "spidertron", "spidertron-remote" }, {
		{ from = "raw-fish", dir = "UP", to = "spidertron" },
	}),

	-- Turrets and their ammo
	tiers("magazines", { "firearm-magazine", "piercing-rounds-magazine", "uranium-rounds-magazine" }),
	tiers("rockets", { "rocket", "explosive-rocket", "atomic-bomb" }),
	tiers("turrets", { "gun-turret", "laser-turret", "flamethrower-turret", "artillery-turret", "rocket-turret", "tesla-turret", "railgun-turret" }),
	row("gun-turret", { "firearm-magazine", "gun-turret" }, {
		{ from = "piercing-rounds-magazine", dir = "RIGHT", to = "gun-turret" },
		{ from = "piercing-rounds-magazine", dir = "LEFT", to = "gun-turret" },
		{ from = "uranium-rounds-magazine", dir = "RIGHT", to = "gun-turret" },
		{ from = "uranium-rounds-magazine", dir = "LEFT", to = "gun-turret" },
	}),
	row("artillery", { "artillery-shell", "artillery-turret" }),
	row("rocket-turret", { "rocket", "rocket-turret", "rocket-launcher" }, {
		{ from = "explosive-rocket", dir = "RIGHT", to = "rocket-turret" },
		{ from = "explosive-rocket", dir = "LEFT", to = "rocket-turret" },
		{ from = "atomic-bomb", dir = "RIGHT", to = "rocket-turret" },
		{ from = "atomic-bomb", dir = "LEFT", to = "rocket-turret" },
	}),
	row("railgun", { "railgun-ammo", "railgun-turret", "railgun" }),
	row("flamethrower", { "flamethrower-ammo", "flamethrower-turret", "flamethrower" }),
	row("tesla", { "tesla-ammo", "teslagun" }),
}