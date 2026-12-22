-- FILE: server/types/air_race.lua
-- Baasha Studio — baasha_events — air race: rings in the sky, a crash respawns you after 5 s with a
-- 10 second penalty (the race helper does that part).

local T = {}
RaceHelper.Apply(T, { mode = 'air', vehicleList = 'air_fixed', speed = 'air' })

local baseStart = T.start

T.start = function(run)
    if type(run.settings.vehicle) ~= 'string' or run.settings.vehicle == '' then
        local pool = Config.Vehicles.air_fixed
        if math.random() < 0.3 then pool = Config.Vehicles.air_heli end
        if type(pool) == 'table' and #pool > 0 then
            run.settings.vehicle = pool[math.random(1, #pool)]
        else
            run.settings.vehicle = 'dodo'
        end
    end
    baseStart(run)
end

EventTypes.SetHandler('air_race', T)
return T
