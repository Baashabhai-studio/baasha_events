-- FILE: client/types/delivery.lua
-- Baasha Studio — baasha_events — delivery has no client-only logic: the objective marker and the
-- [E] progress at the depot and the drop points are handled by client/hud.lua.

local T = {}

function T.start(data) end
function T.stop() end
function T.onUpdate(data) end

EventTypes.SetClientHandler('delivery', T)
return T
