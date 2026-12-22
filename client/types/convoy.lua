-- FILE: client/types/convoy.lua
-- Baasha Studio — baasha_events — convoy: the destination uses the generic [E] interaction, the van
-- health is on the HUD. The client keeps the team blips readable.

local T = {}

function T.start(data) end
function T.stop() end
function T.onUpdate(data) end

EventTypes.SetClientHandler('convoy', T)
return T
