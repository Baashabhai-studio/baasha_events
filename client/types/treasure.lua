-- FILE: client/types/treasure.lua
-- Baasha Studio — baasha_events — treasure: the search circle is drawn by the HUD, the dig with a
-- progress bar is the generic [E] interaction. Nothing is drawn client-side that the server hides.

local T = {}

function T.start(data) end
function T.stop() end
function T.onUpdate(data) end

EventTypes.SetClientHandler('treasure', T)
return T
