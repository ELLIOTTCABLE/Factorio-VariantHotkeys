data:extend({
	{
		type = "custom-input",
		name = "VariantHotkeys-up",
		key_sequence = "SHIFT + mouse-wheel-up",
		alternative_key_sequence = "SHIFT + W",
		order = "a",
	},
	{
		type = "custom-input",
		name = "VariantHotkeys-down",
		key_sequence = "SHIFT + mouse-wheel-down",
		alternative_key_sequence = "SHIFT + S",
		order = "b",
	},
	{
		type = "custom-input",
		name = "VariantHotkeys-left",
		key_sequence = "CONTROL + mouse-wheel-down",
		alternative_key_sequence = "SHIFT + A",
		order = "c",
	},
	{
		type = "custom-input",
		name = "VariantHotkeys-right",
		key_sequence = "CONTROL + mouse-wheel-up",
		alternative_key_sequence = "SHIFT + D",
		order = "d",
	},
	{
		type = "custom-input",
		name = "VariantHotkeys-tab-left",
		key_sequence = "CONTROL + SHIFT + mouse-wheel-down",
		alternative_key_sequence = "CONTROL + SHIFT + A",
		order = "e",
	},
	{
		type = "custom-input",
		name = "VariantHotkeys-tab-right",
		key_sequence = "CONTROL + SHIFT + mouse-wheel-up",
		alternative_key_sequence = "CONTROL + SHIFT + D",
		order = "f",
	},
})

-- Sketch HUD: the faint dark disc drawn behind the icons around the cursor. NOTE the path contains this mod's name from info.json.
data:extend({
	{
		type = "sprite",
		name = "VariantHotkeys-hud-sketch-disc",
		filename = "__VariantHotkeys-ec__/graphics/hud-sketch-disc.png",
		size = 512,
		flags = { "no-crop" },
	},
})