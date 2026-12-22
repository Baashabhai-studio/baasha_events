-- FILE: client/types/fishing.lua
-- Baasha Studio — baasha_events — fishing: stand in a zone, press E and win the timing minigame.
-- The server decides the fish and the weight.

local T = {}

function T.start(data) end

--- Called by the generic [E] interaction when the objective is a fishing zone.
function T.interact(ctx)
    if Minigames and Minigames.Fishing() then return true end
    return false
end

function T.onUpdate(data) end

function T.stop() end

EventTypes.SetClientHandler('fishing', T)
return T
