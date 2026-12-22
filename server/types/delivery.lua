-- FILE: server/types/delivery.lua
-- Baasha Studio — baasha_events — delivery: load parcels at the depot, drop them all over the city.

local T = {}
local BATCH = 3

---@param run table
---@param kind string
---@return table|nil
local function pointOf(run, kind)
    return Runs.Points(run, kind)[1]
end

---@param run table
---@param src number
local function objectiveDepot(run, src)
    local p = Runs.Player(run, src)
    local depot = pointOf(run, 'depot')
    if not p or not depot then return end
    p.target = nil
    Runs.SetObjective(run, src, depot, { label = L('point.depot'), mode = 'vehicle' })
    Runs.SetGoal(run, src, L('hud.deliveries', { count = tonumber(p.deliveries) or 0 }))
end

---@param run table
---@param src number
local function objectiveDrop(run, src)
    local p = Runs.Player(run, src)
    if not p then return end
    local drops = Runs.Points(run, 'drop')
    if #drops == 0 then return end
    local point = drops[math.random(1, #drops)]
    p.target = point
    p.targetIndex = nil
    for index = 1, #drops do
        if drops[index] == point then p.targetIndex = index end
    end
    Runs.SetObjective(run, src, point, { label = L('point.drop'), mode = 'vehicle' })
    Runs.SetGoal(run, src, L('hud.deliveries', { count = tonumber(p.deliveries) or 0 }))
end

function T.start(run)
    local start = pointOf(run, 'start') or pointOf(run, 'grid')
    local model = run.settings.vehicle or 'speedo'
    for index = 1, #run.order do
        local src = run.order[index]
        local p = Runs.Player(run, src)
        if p and start then
            local radians = math.rad(tonumber(start.heading) or 0.0)
            local fx, fy = -math.sin(radians), math.cos(radians)
            local rx, ry = fy, -fx
            local column = math.floor((index - 1) / 2)
            local side = ((index - 1) % 2 == 0) and -1 or 1
            local point = {
                x = start.x + fx * (column * 8.0) + rx * (side * 3.4),
                y = start.y + fy * (column * 8.0) + ry * (side * 3.4),
                z = start.z,
                heading = start.heading,
            }
            local vehicle = Runs.SpawnVehicle(run, model, point, { heading = start.heading, plate = 'EVENT' })
            if vehicle ~= 0 then
                Runs.Teleport(run, src, point, { vehicle = vehicle, seat = -1 })
                p.vehicle = vehicle
                if Bridge.Keys.IsSupported() then
                    Bridge.Keys.GiveKeys(src, GetVehicleNumberPlateText(vehicle))
                end
            else
                Runs.Teleport(run, src, point)
            end
            p.parcels = 0
            p.carry = 0
            p.deliveries = 0
            p.progress = 0
            objectiveDepot(run, src)
        end
    end
end

function T.onAction(run, src, action, data)
    local p = Runs.Player(run, src)
    if not p then return end

    if action == 'pickup' then
        if (tonumber(p.carry) or 0) > 0 then return end
        local depot = pointOf(run, 'depot')
        if not depot then return end
        if not Runs.Check(run, src, depot, { mode = 'vehicle', speed = 'car' }) then return end
        p.carry = BATCH
        p.pickups = (tonumber(p.pickups) or 0) + 1
        objectiveDrop(run, src)
        Runs.Notify(src, L('hud.deliveries', { count = tonumber(p.deliveries) or 0 }) .. '  ·  +' .. BATCH, 'info')
    elseif action == 'deliver' then
        if (tonumber(p.carry) or 0) <= 0 or not p.target then return end
        if not Runs.Check(run, src, p.target, { mode = 'vehicle', speed = 'car' }) then return end

        p.carry = (tonumber(p.carry) or 1) - 1
        p.deliveries = (tonumber(p.deliveries) or 0) + 1
        p.score = p.deliveries
        p.progress = p.deliveries
        Runs.SetGoal(run, src, L('hud.deliveries', { count = p.deliveries }))
        if Progress then Progress.AddMetric(src, 'parcels', 1) end

        if p.carry > 0 then
            objectiveDrop(run, src)
        else
            objectiveDepot(run, src)
        end
    end
end

function T.tick(run, left)
    -- the HUD is refreshed by the engine; nothing else to do per second
end

function T.finish(run)
    return Runs.ResultsBy(run, 'score')
end

EventTypes.SetHandler('delivery', T)
return T
