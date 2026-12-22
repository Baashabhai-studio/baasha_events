-- FILE: server/types/car_race.lua
-- Baasha Studio — baasha_events — car race: fastest through every checkpoint, laps from settings.

local T = {}
RaceHelper.Apply(T, { mode = 'car', vehicleList = 'car_race', speed = 'car' })

EventTypes.SetHandler('car_race', T)
return T
