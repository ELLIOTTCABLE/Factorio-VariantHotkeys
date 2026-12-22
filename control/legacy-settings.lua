-- Older versions had a single Mode setting, which is now split into Arrangement and Looping.
-- The old setting is still declared (hidden) so its value survives, and this file copies it into the new pair once:
-- when a player joins, and when a save first loads a version with the new settings.
-- It only does so while the new pair is untouched, so it never overrides a choice made in the new settings.

-- The first release that has the Arrangement setting. Keep this in step with info.json when releasing.
local FIRST_VERSION_WITH_ARRANGEMENT = "1.6.0"

---@param player LuaPlayer
local function translate(player)
	local settings = player.mod_settings
	local legacy = settings["VariantHotkeys-mode"].value
	if settings["VariantHotkeys-arrangement"].value ~= prototypes.mod_setting["VariantHotkeys-arrangement"].default_value
		or settings["VariantHotkeys-looping"].value ~= prototypes.mod_setting["VariantHotkeys-looping"].default_value
		or legacy == prototypes.mod_setting["VariantHotkeys-mode"].default_value then
		return
	end
	if legacy == "factoriopedia-non-looping" then
		settings["VariantHotkeys-arrangement"] = { value = "factoriopedia" }
		settings["VariantHotkeys-looping"] = { value = false }
	elseif legacy == "handmade" then
		settings["VariantHotkeys-arrangement"] = { value = "handmade" }
		settings["VariantHotkeys-looping"] = { value = true }
	end
end

script.on_event(defines.events.on_player_created, function(event)
	local player = game.get_player(event.player_index)
	if player ~= nil then translate(player) end
end)

script.on_configuration_changed(function(data)
	local change = data.mod_changes[script.mod_name]
	if change == nil then return end
	-- old_version is nil when this mod was just added to the save.
	if change.old_version == nil or helpers.compare_versions(change.old_version, FIRST_VERSION_WITH_ARRANGEMENT) < 0 then
		for _, player in pairs(game.players) do
			translate(player)
		end
	end
end)