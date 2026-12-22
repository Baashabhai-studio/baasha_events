-- FILE: server/types/offroad_race.lua
-- Baasha Studio — baasha_events — off-road race: same rules as a car race, off-road vehicles.

local T = {}
RaceHelper.Apply(T, { mode = 'car', vehicleList = 'offroad', speed = 'car' })

EventTypes.SetHandler('offroad_race', T)
return T
