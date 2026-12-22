-- FILE: server/types/trucking.lua
-- Baasha Studio — baasha_events — trucking: hook the trailer, deliver it to 1-3 drops. Time and the
-- health of the trailer make the score. A detached trailer has to be re-attached.

local T = {}

---@param run table
---@return table|nil
local function dropAt(run, index)
    local drops = Runs.Points(run, 'drop')
    return drops[index]
end

---@param run table
---@param src number
local function objectiveTrailer(run, src)
    local p = Runs.Player(run, src)
    local trailer = Runs.Points(run, 'trailer')[1]
    if not p or not trailer then return end
    Runs.SetObjective(run, src, trailer, { label = L('point.trailer'), mode = 'vehicle' })
    Runs.SetGoal(run, src, L('hud.deliver', { count = 0 }))
end

---@param run table
---@param src number
local function objectiveDrop(run, src)
    local p = Runs.Player(run, src)
    if not p then return end
    local drop = dropAt(run, tonumber(p.dropIndex) or 1)
    if not drop then return end
    Runs.SetObjective(run, src, drop, { label = L('point.drop'), mode = 'vehicle' })
    Runs.SetGoal(run, src, L('hud.deliver', { count = tonumber(p.delivered) or 0 }))
end

function T.start(run)
    local start = Runs.Points(run, 'start')[1]
    local model = run.settings.vehicle or 'phantom'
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
                x = start.x + fx * (column * 14.0) + rx * (side * 5.0),
                y = start.y + fy * (column * 14.0) + ry * (side * 5.0),
                z = start.z,
                heading = start.heading,
            }
            local truck = Runs.SpawnVehicle(run, model, point, { heading = start.heading, plate = 'EVENT' })
            if truck ~= 0 then
                Runs.Teleport(run, src, point, { vehicle = truck, seat = -1 })
                p.vehicle = truck
                if Bridge.Keys.IsSupported() then
                    Bridge.Keys.GiveKeys(src, GetVehicleNumberPlateText(truck))
                end
            else
                Runs.Teleport(run, src, point)
            end

            -- one trailer per player, at the trailer point (offset so they never stack)
            local trailerPoint = Runs.Points(run, 'trailer')[1]
            if trailerPoint and truck ~= 0 then
                local trailerSpot = {
                    x = trailerPoint.x + fx * (column * 14.0) + rx * (side * 5.0),
                    y = trailerPoint.y + fy * (column * 14.0) + ry * (side * 5.0),
                    z = trailerPoint.z,
                    heading = trailerPoint.heading,
                }
                local trailer = Runs.SpawnVehicle(run, Config.Trucks.trailer, trailerSpot,
                    { heading = trailerPoint.heading, plate = 'EVENT' })
                p.trailer = trailer
            end

            p.delivered = 0
            p.dropIndex = 1
            p.score = 0
            p.progress = 0
            p.attached = false
            objectiveTrailer(run, src)
        end
    end
end

---@param run table
---@param src number
---@return number
local function trailerHealth(run, src)
    local p = Runs.Player(run, src)
    if not p or not p.trailer or p.trailer == 0 or not DoesEntityExist(p.trailer) then return 0 end
    return math.max(0, GetEntityHealth(p.trailer))
end

function T.onAction(run, src, action, data)
    local p = Runs.Player(run, src)
    if not p then return end

    if action == 'attach' then
        if not Runs.Throttle(src, 'attach', 1500) then return end
        local trailerPoint = Runs.Points(run, 'trailer')[1]
        local truck = tonumber(p.vehicle) or 0
        if not trailerPoint or truck == 0 or not DoesEntityExist(truck) then return end
        if not Runs.Check(run, src, trailerPoint, { distance = 20.0, speed = 'car', mode = 'vehicle' }) then return end
        if not p.trailer or p.trailer == 0 or not DoesEntityExist(p.trailer) then
            Runs.Notify(src, L('errors.something_wrong'), 'error')
            return
        end
        local truckNet = NetworkGetNetworkIdFromEntity(truck)
        local trailerNet = NetworkGetNetworkIdFromEntity(p.trailer)
        TriggerClientEvent('baasha_events:client:attachTrailer', src, { truckNet = truckNet, trailerNet = trailerNet })
        p.attached = true
        Runs.Notify(src, L('point.trailer') .. ' ' .. L('common.confirm'), 'success')
        objectiveDrop(run, src)
    elseif action == 'deliver' then
        if not Runs.Throttle(src, 'deliver', 1500) then return end
        local drop = dropAt(run, tonumber(p.dropIndex) or 1)
        if not drop then return end
        if not Runs.Check(run, src, drop, { mode = 'vehicle', speed = 'car' }) then return end

        if not p.attached then
            Runs.Notify(src, L('errors.vehicle_required'), 'warning')
            return
        end

        local health = trailerHealth(run, src)
        local healthRatio = math.max(0.0, math.min(1.0, health / (tonumber(Config.Trucking.trailerHealth) or 1000.0)))
        local remaining = math.max(0, math.ceil(((tonumber(run.endsMs) or 0) - GetGameTimer()) / 1000))
        local add = math.floor(1000 + healthRatio * 1000 + math.min(600, remaining / 3))

        p.delivered = (tonumber(p.delivered) or 0) + 1
        p.dropIndex = (tonumber(p.dropIndex) or 1) + 1
        p.score = (tonumber(p.score) or 0) + add
        p.progress = p.delivered
        Runs.SetGoal(run, src, L('hud.deliver', { count = p.delivered }))
        Runs.Notify(src, L('hud.deliver', { count = p.delivered }) .. '  +' .. add, 'success')

        local nextDrop = dropAt(run, p.dropIndex)
        if nextDrop then
            objectiveDrop(run, src)
        else
            Runs.Finished(run, src, { message = L('results.finished') })
            local allDone = true
            for other in pairs(run.players) do
                local otherPlayer = Runs.Player(run, other)
                if otherPlayer and not otherPlayer.finished then allDone = false break end
            end
            if allDone then Runs.Finish(run, 'finished') end
        end
    elseif action == 'trailerState' then
        local attached = type(data) == 'table' and data.attached == true
        if p.attached ~= attached then
            p.attached = attached
            if not attached then
                Runs.Notify(src, L('point.trailer') .. ': ' .. L('errors.wrong_spot'), 'warning')
            end
        end
    end
end

function T.tick(run)
    for src, p in pairs(run.players) do
        -- a destroyed trailer ends that player's run
        if p.trailer and p.trailer ~= 0 and DoesEntityExist(p.trailer) then
            if GetEntityHealth(p.trailer) <= 0 and not p.finished and not p.dnf then
                p.dnf = true
                p.progress = 0
                Runs.ClearObjective(src)
                Runs.SetGoal(run, src, L('results.dnf'))
                Runs.Notify(src, L('results.dnf'), 'error')
            end
        end
    end
end

function T.finish(run)
    return Runs.ResultsBy(run, 'score')
end

EventTypes.SetHandler('trucking', T)
return T
