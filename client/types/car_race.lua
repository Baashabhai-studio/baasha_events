-- FILE: client/types/car_race.lua
-- Baasha Studio — baasha_events — car race on the client: the shared race helper (buoys, collision).

local T = {}

function T.start(data) if RaceClient then RaceClient.start(data) end end
function T.stop() if RaceClient then RaceClient.stop() end end
function T.onUpdate(data) if RaceClient then RaceClient.onUpdate(data) end end
function T.draw(ctx) if RaceClient then RaceClient.draw(ctx) end end

EventTypes.SetClientHandler('car_race', T)
return T
