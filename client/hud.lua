-- FILE: client/hud.lua
-- Baasha Studio — baasha_events — the in-world objective: marker, blip, area circle and distance.

HUD = {
    objective = nil,
    blip = nil,
    text = nil,
    areaMarkers = {},
    buoys = {},
    lastKind = nil,
}

local BLIP_SPRITES = {
    checkpoint = 1,
    finish = 38,
    grid = 38,
    start = 1,
    depot = 477,
    drop = 478,
    treasure = 501,
    zone = 68,
    target = 184,
    ring = 64,
    trailer = 479,
    npc = 480,
    hospital = 61,
    vault = 475,
    loot = 478,
    escape = 38,
    route = 1,
    dest = 38,
    attack = 84,
    hostage = 480,
    extract = 61,
    arena = 1,
    area = 1,
    stage = 1,
}

--- Delete the current blip.
local function clearBlip()
    if HUD.blip then
        if DoesBlipExist(HUD.blip) then RemoveBlip(HUD.blip) end
        HUD.blip = nil
    end
end

--- Remove every buoy / extra marker.
function HUD.ClearExtras()
    for index = 1, #HUD.buoys do
        local entity = HUD.buoys[index]
        if entity and entity ~= 0 and DoesEntityExist(entity) then DeleteEntity(entity) end
    end
    HUD.buoys = {}
    HUD.areaMarkers = {}
end

--- A short label for the objective.
---@param objective table|nil
---@return string
function HUD.Label(objective)
    if not objective then return '' end
    return tostring(objective.label or L('point.' .. tostring(objective.kind or 'checkpoint')))
end

--- Set the objective the player is heading to (nil clears it).
---@param objective table|nil
function HUD.Set(objective)
    HUD.objective = objective
    clearBlip()
    HUD.HideText()
    if not objective then
        HUD.ClearExtras()
        HUD.lastKind = nil
        return
    end

    if objective.kind == 'target' and (tonumber(objective.radius) or 0) > 0 then
        -- a photo clue is an area on the map, not the exact spot
        local blip = AddBlipForRadius(objective.x, objective.y, objective.z, tonumber(objective.radius))
        if blip and blip ~= 0 then
            SetBlipColour(blip, 5)
            SetBlipAlpha(blip, 80)
            HUD.blip = blip
        end
    elseif objective.showBlip ~= false then
        local blip = AddBlipForCoord(objective.x, objective.y, objective.z)
        if blip and blip ~= 0 then
            SetBlipSprite(blip, BLIP_SPRITES[objective.kind] or 1)
            SetBlipColour(blip, 5)
            SetBlipScale(blip, 0.85)
            SetBlipAsShortRange(blip, false)
            SetBlipRoute(blip, true)
            SetBlipRouteColour(blip, 5)
            BeginTextCommandSetBlipName('STRING')
            AddTextComponentSubstringPlayerName(HUD.Label(objective))
            EndTextCommandSetBlipName(blip)
            HUD.blip = blip
        end
    end

    if objective.kind ~= HUD.lastKind then
        HUD.lastKind = objective.kind
        HUD.ClearExtras()
    end
end

---@return vector3|nil
local function objectiveCoords()
    local objective = HUD.objective
    if not objective then return nil end
    if not BE.ValidCoords(objective) then return nil end
    return vec3(objective.x + 0.0, objective.y + 0.0, objective.z + 0.0)
end

--- Show the [E] hint (replaces the previous one).
---@param text string
function HUD.ShowText(text)
    if HUD.text == text then return end
    HUD.text = text
    if Bridge.UI and Bridge.UI.ShowText then
        Bridge.UI.ShowText(text, 'left')
    end
end

function HUD.HideText()
    if HUD.text == nil then return end
    HUD.text = nil
    if Bridge.UI and Bridge.UI.HideText then Bridge.UI.HideText() end
end

--- Radius the player has to be inside to interact.
---@param objective table
---@return number
function HUD.InteractDistance(objective)
    local kind = tostring(objective.kind or '')
    if kind == 'target' then return tonumber(Config.Photo and Config.Photo.maxDistance) or 25.0 end
    if kind == 'trailer' then return 4.0 end
    if kind == 'area' or kind == 'zone' or kind == 'arena' then return 2.0 end
    return 3.2
end

--- Distance from the player to the objective.
---@return number
function HUD.Distance()
    local coords = objectiveCoords()
    if not coords then return 9999.0 end
    local ped = PlayerPedId()
    return #(GetEntityCoords(ped) - coords)
end

--- Draw the marker of the current objective (every frame while a run is active).
function HUD.Draw()
    local objective = HUD.objective
    if not objective then return end
    local coords = objectiveCoords()
    if not coords then return end

    local kind = tostring(objective.kind or 'checkpoint')
    local r, g, b = 250, 204, 21
    if kind == 'finish' or kind == 'escape' or kind == 'extract' or kind == 'dest' or kind == 'hospital' then
        r, g, b = 61, 220, 132
    elseif kind == 'attack' or kind == 'enemy' or kind == 'vault' or kind == 'hostage' or kind == 'arena' then
        r, g, b = 239, 68, 68
    end

    local distance = HUD.Distance()
    local ped = PlayerPedId()

    if kind == 'area' or kind == 'arena' or kind == 'zone' or (kind == 'target' and (tonumber(objective.radius) or 0) > 0) then
        local radius = tonumber(objective.radius) or 120.0
        local segments = 40
        for index = 0, segments - 1 do
            local angle = (index / segments) * math.pi * 2
            DrawMarker(1, objective.x + math.cos(angle) * radius, objective.y + math.sin(angle) * radius,
                objective.z - 1.0, 0, 0, 0, 0, 0, 0, 1.6, 1.6, 1.6, r, g, b, 110, false, false, 2, false, nil, nil, false)
        end
        if kind ~= 'target' then
            DrawMarker(1, objective.x, objective.y, objective.z - 1.0, 0, 0, 0, 0, 0, 0,
                radius * 2, radius * 2, 1.0, r, g, b, 12, false, false, 2, false, nil, nil, false)
            -- a small marker at the centre keeps the direction readable
            DrawMarker(20, objective.x, objective.y, objective.z + 2.0, 0, 0, 0, 0, 0, 0,
                0.5, 0.5, 0.5, r, g, b, 60, false, true, 2, false, nil, nil, false)
        end
    elseif kind == 'ring' then
        local height = tonumber(objective.height) or tonumber(objective.z) or 100.0
        DrawMarker(28, objective.x, objective.y, objective.z + height, 0, 0, 0, 0, 0, 0,
            7.0, 7.0, 7.0, r, g, b, 90, false, true, 2, false, nil, nil, false)
        DrawMarker(1, objective.x, objective.y, objective.z + height - 1.0, 0, 0, 0, 0, 0, 0,
            14.0, 14.0, 1.0, r, g, b, 35, false, false, 2, false, nil, nil, false)
    else
        DrawMarker(1, objective.x, objective.y, objective.z - 0.95, 0, 0, 0, 0, 0, 0,
            2.4, 2.4, 1.2, r, g, b, 110, false, false, 2, false, nil, nil, false)
        DrawMarker(20, objective.x, objective.y, objective.z + 1.6, 0, 0, 0, 0, 0, 0,
            0.42, 0.42, 0.42, r, g, b, 90, false, true, 2, false, nil, nil, false)
    end

    -- the distance under the marker, only when it is close enough to read
    if distance < 220.0 then
        local onScreen, screenX, screenY = GetScreenCoordFromWorldCoord(objective.x, objective.y, objective.z + 1.4)
        if onScreen and screenX and screenY then
            SetTextScale(0.30, 0.30)
            SetTextFont(4)
            SetTextColour(r, g, b, 235)
            SetTextCentre(true)
            SetTextOutline()
            BeginTextCommandDisplayText('STRING')
            AddTextComponentSubstringPlayerName(('%s  %.0fm'):format(HUD.Label(objective), distance))
            EndTextCommandDisplayText(screenX, screenY)
        end
    end

    if kind == 'checkpoint' or kind == 'finish' or kind == 'ring' then
        local radius = (kind == 'ring') and 8.0 or 7.0
        if distance <= radius then
            TriggerEvent('baasha_events:client:touchObjective')
        end
    end
end
