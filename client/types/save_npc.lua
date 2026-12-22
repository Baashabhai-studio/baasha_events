-- FILE: client/types/save_npc.lua
-- Baasha Studio — baasha_events — save the runner: the server gives the hospital objective once the
-- hurt NPC is picked up; standing inside the hospital radius hands the patient over.

local T = {}

---@param point table
---@param distance number
---@return boolean
local function near(point, distance)
    if not BE.ValidCoords(point) then return false end
    local coords = GetEntityCoords(PlayerPedId())
    return BE.Dist2D(coords, point) <= distance
end

function T.start(data) end

function T.onUpdate(data)
    local objective = Client.objective
    if not objective then return end
    if objective.kind == 'hospital' and near(objective, 14.0) then
        Client.Action('deliver_patient', {})
    end
end

function T.stop() end

EventTypes.SetClientHandler('save_npc', T)
return T
