data:extend{
    {
        order = "a",
        name = "VariantHotkeys-arrangement",
        type = "string-setting",
        setting_type = "runtime-per-user",
        allowed_values = {"factoriopedia", "handmade"},
        default_value = "factoriopedia",
    },
    {
        order = "aa",
        name = "VariantHotkeys-looping",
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
    -- Legacy: the old Mode setting, kept hidden so players' existing choice can be carried over to the new settings. The mod never writes it. See control/legacy-settings.lua.
    {
        order = "a",
        name = "VariantHotkeys-mode",
        type = "string-setting",
        setting_type = "runtime-per-user",
        allowed_values = {"factoriopedia-looping", "factoriopedia-non-looping", "handmade"},
        default_value = "factoriopedia-looping",
        hidden = true,
    },
}