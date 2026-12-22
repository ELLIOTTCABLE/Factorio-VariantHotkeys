-- This file creates the "handmade arrangement" of items, from the families listed in control/handmade-families.lua.
-- See control/families.lua for how families become links.

local evaluate = require("control/families")
local families = require("control/handmade-families")

---@type { LOOPING: TransitionTable, NON_LOOPING: TransitionTable, known: { [string]: true } }
return evaluate(families)