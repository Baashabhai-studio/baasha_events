-- FILE: client/types/cycle_race.lua
-- Baasha Studio — baasha_events — bicycle race on the client: racer-to-racer collision is off while
-- the race runs (the shared race helper does it).

local T = {}

function T.start(data) if RaceClient then RaceClient.start(data) end end
function T.stop() if RaceClient then RaceClient.stop() end end
function T.onUpdate(data) if RaceClient then RaceClient.onUpdate(data) end end
function T.draw(ctx) if RaceClient then RaceClient.draw(ctx) end end

EventTypes.SetClientHandler('cycle_race', T)
return T
