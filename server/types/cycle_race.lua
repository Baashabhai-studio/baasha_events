-- FILE: server/types/cycle_race.lua
-- Baasha Studio — baasha_events — bicycle race. The client turns racer-to-racer collision off.

local T = {}
RaceHelper.Apply(T, { mode = 'bike', vehicleList = 'bike', speed = 'bike' })

EventTypes.SetHandler('cycle_race', T)
return T
