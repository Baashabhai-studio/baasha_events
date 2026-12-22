-- FILE: client/types/trucking.lua
-- Baasha Studio — baasha_events — trucking: the trailer, the attach progress and the drop points are
-- all server driven. The client only shows the objective and the distance.

local T = {}

function T.start(data) end
function T.stop() end
function T.onUpdate(data) end

EventTypes.SetClientHandler('trucking', T)
return T
