-- FILE: client/types/koth.lua
-- Baasha Studio — baasha_events — king of the hill: the zone circle is drawn by the HUD, the team
-- score is on the HUD and the team respawn is a server event.

local T = {}

function T.start(data) end
function T.stop() end
function T.onUpdate(data) end

EventTypes.SetClientHandler('koth', T)
return T
