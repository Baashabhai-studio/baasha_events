-- FILE: server/types/boat_race.lua
-- Baasha Studio — baasha_events — boat race: the checkpoints are drawn as buoys on the water.

local T = {}
RaceHelper.Apply(T, { mode = 'boat', vehicleList = 'boat', speed = 'boat' })

EventTypes.SetHandler('boat_race', T)
return T
