-- This file contains types for FMTK / Lua LSP.

---@alias KeyTransitionTable { [string]: string }
---@alias Key "UP" | "DOWN" | "LEFT" | "RIGHT" | "TAB_LEFT" | "TAB_RIGHT"
---@alias TransitionTable { [Key]: KeyTransitionTable }

-- The shapes of a Handmade family; see control/families.lua.
---@alias FamilyLink { from: string, dir: "UP" | "DOWN" | "LEFT" | "RIGHT", to: string }
---@alias Variant (string | false)[] | { anchor: string? }
---@alias Family { id: string, variants: Variant[], links: FamilyLink[]? }