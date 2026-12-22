-- FILE: client/types/boat_race.lua
-- Baasha Studio — baasha_events — boat race on the client: a buoy is placed at every checkpoint.

local T = {}

function T.start(data) if RaceClient then RaceClient.start(data) end end
function T.stop() if RaceClient then RaceClient.stop() end end
function T.onUpdate(data) if RaceClient then RaceClient.onUpdate(data) end end
function T.draw(ctx) if RaceClient then RaceClient.draw(ctx) end end

EventTypes.SetClientHandler('boat_race', T)
return T
