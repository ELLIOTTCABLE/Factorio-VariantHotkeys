data:extend{
    {
        order = "a",
        name = "VariantHotkeys-mode",
        type = "string-setting",
        setting_type = "runtime-per-user",
		allowed_values = {"factoriopedia-looping", "factoriopedia-non-looping", "handmade"},
        default_value = "factoriopedia-looping",
    },
    {
        order = "ab",
        name = "VariantHotkeys-respect-hide-unresearched",
        type = "bool-setting",
        setting_type = "runtime-per-user",
        default_value = true,
    },
    {
        order = "b",
        name = "VariantHotkeys-switch-message",
        type = "bool-setting",
        setting_type = "runtime-per-user",
        default_value = false,
    },
    {
        order = "c",
        name = "VariantHotkeys-keep-held-quality",
        type = "bool-setting",
        setting_type = "runtime-per-user",
        default_value = false,
    },
    {
        order = "d",
        name = "VariantHotkeys-match-hovered-quality",
        type = "bool-setting",
        setting_type = "runtime-per-user",
        default_value = false,
    },
}