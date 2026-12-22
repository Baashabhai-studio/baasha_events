-- FILE: client/types/_race.lua
-- Baasha Studio — baasha_events — the shared client side of every race: boat buoys and the
-- racer-to-racer collision switch for bicycle races.

local T = {
    mode = nil,
    buoys = {},
}

local function deleteBuoys()
    for index = 1, #T.buoys do
        local entity = T.buoys[index]
        if entity and entity ~= 0 and DoesEntityExist(entity) then DeleteEntity(entity) end
    end
    T.buoys = {}
end

--- Put a buoy at a boat checkpoint (once per checkpoint index).
---@param objective table
local function ensureBuoy(objective)
    local index = tonumber(objective.index) or 0
    if index <= 0 or T.buoys[index] then return end
    local model = GetHashKey('prop_beach_buoy_01')
    if not IsModelInCdimage(model) then return end
    RequestModel(model)
    local deadline = GetGameTimer() + 2000
    while not HasModelLoaded(model) and GetGameTimer() < deadline do Wait(10) end
    if not HasModelLoaded(model) then return end
    local entity = CreateObject(model, objective.x, objective.y, objective.z, true, true, false)
    if entity and entity ~= 0 then
        PlaceObjectOnGroundProperly(entity)
        FreezeEntityPosition(entity, true)
        T.buoys[index] = entity
    end
    SetModelAsNoLongerNeeded(model)
end

--- Keep event racers from bumping into each other (bicycle races only).
local function noRacerCollision()
    local run = Client.run
    if not run then return end
    local ped = PlayerPedId()
    local myId = GetPlayerServerId(PlayerId())
    for _, playerIndex in ipairs(GetActivePlayers()) do
        local serverId = GetPlayerServerId(playerIndex)
        if serverId ~= myId then
            local state = Player(serverId).state
            if state and state.baashaEvent == run.id then
                local otherPed = GetPlayerPed(playerIndex)
                if otherPed and otherPed ~= 0 then
                    SetEntityNoCollisionEntity(ped, otherPed, true)
                    local mine = GetVehiclePedIsIn(ped, false)
                    local other = GetVehiclePedIsIn(otherPed, false)
                    if mine and mine ~= 0 and other and other ~= 0 then
                        SetEntityNoCollisionEntity(mine, other, true)
                    end
                end
            end
        end
    end
end

function T.start(data)
    T.mode = type(data) == 'table' and type(data.settings) == 'table' and data.settings.mode or nil
    deleteBuoys()
end

function T.draw(ctx)
    if not ctx or not ctx.objective then return end
    local mode = T.mode
    if ctx.objective.mode == 'boat' or mode == 'boat' then
        if ctx.objective.kind == 'checkpoint' or ctx.objective.kind == 'finish' then
            ensureBuoy(ctx.objective)
        end
    end
end

function T.onUpdate(data)
    if T.mode == 'bike' then noRacerCollision() end
end

function T.stop()
    deleteBuoys()
    T.mode = nil
end

-- the race type files below reuse this table
RaceClient = T

return T
