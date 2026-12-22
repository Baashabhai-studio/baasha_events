-- FILE: client/types/marathon.lua
-- Baasha Studio — baasha_events — marathon: the race helper keeps the boat buoys and the collision
-- switch; the server changes the vehicle and the objective at every stage.

local T = {}

function T.start(data) if RaceClient then RaceClient.start(data) end end
function T.stop() if RaceClient then RaceClient.stop() end end
function T.onUpdate(data) if RaceClient then RaceClient.onUpdate(data) end end
function T.draw(ctx) if RaceClient then RaceClient.draw(ctx) end end

EventTypes.SetClientHandler('marathon', T)
return T
