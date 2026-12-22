-- FILE: server/types/hiking.lua
-- Baasha Studio — baasha_events — hiking: on foot only, reach every checkpoint and the finish.
-- A player who gets into a vehicle is removed from the run.

local T = {}
RaceHelper.Apply(T, { mode = 'foot', speed = 'foot' })

local baseOnAction = T.onAction

T.onAction = function(run, src, action, data)
    if action == 'vehicle' or Bridge.State.IsInVehicle(src) then
        Runs.RemovePlayer(run, src, 'foot_only', {})
        return
    end
    return baseOnAction(run, src, action, data)
end

EventTypes.SetHandler('hiking', T)
return T
