-- FILE: client/types/heist.lua
-- Baasha Studio — baasha_events — heist: the vault, the loot spots and the escape point use the
-- generic [E] interaction. Nothing client-only is needed here.

local T = {}

function T.start(data) end
function T.stop() end
function T.onUpdate(data) end

EventTypes.SetClientHandler('heist', T)
return T
