-- FILE: client/types/air_race.lua
-- Baasha Studio — baasha_events — air race on the client: the countdown and the crash report are
-- handled by client/main.lua, the rings are drawn by the HUD.

local T = {}

function T.start(data) if RaceClient then RaceClient.start(data) end end
function T.stop() if RaceClient then RaceClient.stop() end end
function T.onUpdate(data) if RaceClient then RaceClient.onUpdate(data) end end
function T.draw(ctx) if RaceClient then RaceClient.draw(ctx) end end

EventTypes.SetClientHandler('air_race', T)
return T
