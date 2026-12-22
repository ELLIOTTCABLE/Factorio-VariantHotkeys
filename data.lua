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

-- Sketch HUD: lets control/hud-sketch.lua see where left clicks land on screen, to learn where the quickbar is. Does not consume the click.
data:extend({
	{
		type = "custom-input",
		name = "VariantHotkeys-hud-sketch-click",
		key_sequence = "mouse-button-1",
		consuming = "none",
		hidden = true,
		order = "z",
	},
})