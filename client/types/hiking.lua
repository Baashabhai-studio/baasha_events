-- FILE: client/types/hiking.lua
-- Baasha Studio — baasha_events — hiking: on foot only. A player who gets into a vehicle is removed
-- by the server; the client tells it once and keeps the notice readable.

local T = {}

function T.start(data) end

function T.onUpdate(data)
    local ped = PlayerPedId()
    if IsPedInAnyVehicle(ped, false) then
        if not T.warned then
            T.warned = true
            Client.Notify(L('errors.foot_only'), 'warning')
        end
        Client.Action('vehicle', {})
    else
        T.warned = false
    end
end

function T.stop()
    T.warned = false
end

EventTypes.SetClientHandler('hiking', T)
return T
