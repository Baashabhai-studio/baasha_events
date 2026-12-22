-- FILE: client/types/survival.lua
-- Baasha Studio — baasha_events — survival: the arena circle is drawn by the HUD, the wave state is
-- on the HUD and every kill is reported by client/main.lua.

local T = {}

function T.start(data) end
function T.stop() end
function T.onUpdate(data) end

EventTypes.SetClientHandler('survival', T)
return T
