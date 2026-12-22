-- FILE: server/types/_race.lua
-- Baasha Studio — baasha_events — the one race helper behind car, offroad, boat, air, cycle and the
-- marathon stages. Loaded before the other type files (the "_" sorts first).

RaceHelper = {}

---@param run table
---@param kind string
---@return table|nil
local function pointOf(run, kind)
    local list = Runs.Points(run, kind)
    return list[1]
end

--- The model a player should get.
---@param run table
---@param listKey string
---@param index number
---@return string
local function modelFor(run, listKey, index)
    local single = run.settings.vehicle
    if type(single) == 'string' and single ~= '' then return single end
    local list = (Config.Vehicles or {})[listKey] or {}
    if #list == 0 then return 'sultan' end
    return list[((index - 1) % #list) + 1]
end

--- Place everyone on the grid, spawn the vehicles and start the countdown.
---@param run table
---@param cfg table
local function placeOnGrid(run, cfg)
    local grid = pointOf(run, 'grid') or pointOf(run, 'start')
    if not grid then return end
    local heading = tonumber(grid.heading) or 0.0
    local radians = math.rad(heading)
    local fx, fy = -math.sin(radians), math.cos(radians)
    local rx, ry = fy, -fx
    local frozen = {}

    for index = 1, #run.order do
        local src = run.order[index]
        local p = Runs.Player(run, src)
        if p then
            local column = math.floor((index - 1) / 2)
            local side = ((index - 1) % 2 == 0) and -1 or 1
            local point = {
                x = grid.x + fx * (column * 9.0) + rx * (side * 3.6),
                y = grid.y + fy * (column * 9.0) + ry * (side * 3.6),
                z = grid.z,
                heading = heading,
                kind = 'grid',
            }
            if cfg.mode == 'air' then point.z = grid.z + 2.0 end

            if cfg.mode ~= 'foot' then
                local model = modelFor(run, cfg.vehicleList, index)
                local vehicle = Runs.SpawnVehicle(run, model, point, { heading = heading, plate = 'EVENT', water = cfg.mode == 'boat' })
                if vehicle ~= 0 then
                    Runs.Teleport(run, src, point, { vehicle = vehicle, seat = -1 })
                    p.vehicle = vehicle
                    p.model = model
                    frozen[#frozen + 1] = vehicle
                    FreezeEntityPosition(vehicle, true)
                    if Bridge.Keys.IsSupported() then
                        Bridge.Keys.GiveKeys(src, GetVehicleNumberPlateText(vehicle))
                    end
                else
                    Runs.Teleport(run, src, point)
                end
            else
                Runs.Teleport(run, src, point)
            end

            p.cp = 1
            p.lap = 1
            p.penalty = 0
            p.bestCpAt = GetGameTimer()
            p.finished = false
        end
    end

    local first = Runs.Points(run, 'checkpoint')[1]
    if first then
        for src in pairs(run.players) do
            Runs.SetObjective(run, src, first, {
                index = 1, total = #Runs.Points(run, 'checkpoint'), mode = cfg.mode,
            })
            Runs.SetGoal(run, src, L('hud.checkpoint', {
                current = 1, total = #Runs.Points(run, 'checkpoint'),
            }))
        end
    end

    -- 3-2-1-GO: the client shows the countdown, the server unfreezes after it
    CreateThread(function()
        Wait(3600)
        for index = 1, #frozen do
            if DoesEntityExist(frozen[index]) then FreezeEntityPosition(frozen[index], false) end
        end
        for src in pairs(run.players) do
            TriggerClientEvent('baasha_events:client:raceGo', src)
        end
    end)
end

--- Build the handler of one race type.
--- cfg = { mode = 'car'|'bike'|'boat'|'air'|'foot', vehicleList = 'car_race', speed = 'car' }
---@param handler table
---@param cfg table
function RaceHelper.Apply(handler, cfg)
    cfg = type(cfg) == 'table' and cfg or {}
    handler.race = true

    function handler.start(run)
        run.raceMode = cfg.mode or 'car'
        run.raceStart = GetGameTimer()
        placeOnGrid(run, cfg)
    end

    local function nextTarget(run, p)
        local checkpoints = Runs.Points(run, 'checkpoint')
        if p.cp <= #checkpoints then
            return checkpoints[p.cp], p.cp, #checkpoints
        end
        local finish = Runs.Points(run, 'finish')[1]
        if finish then return finish, #checkpoints + 1, #checkpoints + 1 end
        return nil
    end

    local function sendTarget(run, src, p)
        local point, index, total = nextTarget(run, p)
        if not point then return end
        Runs.SetObjective(run, src, point, { index = index, total = total, mode = cfg.mode })
        if p.cp > #Runs.Points(run, 'checkpoint') then
            Runs.SetGoal(run, src, L('hud.checkpoint', { current = total, total = total }))
        elseif (tonumber(p.lap) or 1) > 1 then
            Runs.SetGoal(run, src, L('hud.lap', {
                current = p.lap, total = tonumber(run.settings.laps) or 1,
            }) .. '  ·  ' .. L('hud.checkpoint', { current = p.cp, total = #Runs.Points(run, 'checkpoint') }))
        else
            Runs.SetGoal(run, src, L('hud.checkpoint', { current = p.cp, total = #Runs.Points(run, 'checkpoint') }))
        end
    end

    local function finishPlayer(run, src, p)
        if p.finished then return end
        p.finished = true
        p.timeMs = (GetGameTimer() - (run.startedMs or GetGameTimer())) + (tonumber(p.penalty) or 0)
        p.progress = 9999
        Runs.ClearObjective(src)
        Runs.SetGoal(run, src, L('results.finished'))
        Runs.Notify(src, L('results.finished') .. ': ' .. BE.FormatTime(p.timeMs / 1000.0), 'success')

        local allDone = true
        for _, other in pairs(run.players) do
            if not other.finished then allDone = false break end
        end
        if allDone then
            CreateThread(function()
                Wait(1500)
                Runs.Finish(run, 'finished')
            end)
        end
    end

    function handler.onAction(run, src, action, data)
        local p = Runs.Player(run, src)
        if not p or p.finished then return end

        if action == 'checkpoint' then
            local point = nextTarget(run, p)
            if not point then return end
            local ok = Runs.Check(run, src, point, { speed = cfg.speed or 'car', mode = cfg.mode == 'air' and 'air'
                or (cfg.mode == 'foot' and 'default' or 'vehicle') })
            if not ok then return end

            local checkpoints = Runs.Points(run, 'checkpoint')
            if p.cp <= #checkpoints then
                p.cp = p.cp + 1
                p.progress = ((tonumber(p.lap) or 1) - 1) * math.max(1, #checkpoints) + p.cp
                if p.cp > #checkpoints then
                    local laps = tonumber(run.settings.laps) or 1
                    if (tonumber(p.lap) or 1) < laps then
                        p.lap = (tonumber(p.lap) or 1) + 1
                        p.cp = 1
                    end
                end
                Runs.SetGoal(run, src, L('hud.checkpoint', {
                    current = math.min(p.cp, #checkpoints), total = #checkpoints,
                }))
                sendTarget(run, src, p)
            else
                finishPlayer(run, src, p)
            end
        elseif action == 'crash' then
            if cfg.mode ~= 'air' then return end
            if p.pendingRespawn then return end
            p.pendingRespawn = true
            p.penalty = (tonumber(p.penalty) or 0) + 10000
            Runs.Notify(src, '+' .. L('common.seconds', { count = 10 }), 'warning')
            CreateThread(function()
                Wait(5000)
                local stillRun = Runs.list[run.id]
                if not stillRun or stillRun.state ~= 'running' then return end
                local current = Runs.Player(run, src)
                if not current then return end
                local checkpoints = Runs.Points(run, 'checkpoint')
                local target = (current.cp <= #checkpoints) and checkpoints[math.max(1, current.cp)]
                    or RunLastPoint(run, checkpoints)
                if target then
                    -- a fresh aircraft at the last checkpoint, then the client comes back to life
                    if tonumber(current.vehicle) ~= 0 and DoesEntityExist(current.vehicle) then
                        DeleteEntity(current.vehicle)
                    end
                    local model = current.model or run.settings.vehicle or 'dodo'
                    local point = { x = target.x, y = target.y, z = target.z + 120.0, heading = target.heading }
                    local vehicle = Runs.SpawnVehicle(run, model, point, { heading = target.heading, plate = 'EVENT' })
                    if vehicle ~= 0 then
                        current.vehicle = vehicle
                        Runs.Teleport(run, src, point, { vehicle = vehicle, seat = -1 })
                        if Bridge.Keys.IsSupported() then
                            Bridge.Keys.GiveKeys(src, GetVehicleNumberPlateText(vehicle))
                        end
                    else
                        Runs.Teleport(run, src, point)
                    end
                    TriggerClientEvent('baasha_events:client:respawn', src, {
                        x = point.x, y = point.y, z = point.z, heading = point.heading,
                        vehicleNet = vehicle ~= 0 and NetworkGetNetworkIdFromEntity(vehicle) or 0,
                    })
                end
                current.pendingRespawn = false
            end)
        elseif action == 'respawn' then
            -- a player back on their feet after a crash
            local checkpoints = Runs.Points(run, 'checkpoint')
            local target = checkpoints[math.max(1, p.cp)] or checkpoints[#checkpoints]
            if target then Runs.Teleport(run, src, target) end
        end
    end

    function handler.tick(run, left)
        -- nothing per second: checkpoints are event driven
    end

    function handler.finish(run)
        local results = {}
        local finished = {}
        local rest = {}
        for src, p in pairs(run.players) do
            local row = {
                src = src, name = p.name, team = p.team,
                timeMs = tonumber(p.timeMs) or 0,
                score = tonumber(p.score) or 0,
                finished = p.finished == true,
                progress = tonumber(p.progress) or 0,
            }
            if p.finished then finished[#finished + 1] = row else rest[#rest + 1] = row end
        end
        table.sort(finished, function(a, b) return a.timeMs < b.timeMs end)
        table.sort(rest, function(a, b)
            if a.progress ~= b.progress then return a.progress > b.progress end
            return tostring(a.name) < tostring(b.name)
        end)
        for index = 1, #finished do results[#results + 1] = finished[index] end
        for index = 1, #rest do results[#results + 1] = rest[index] end
        return results
    end
end

--- The finish point of a run (used by the crash respawn).
---@param run table
---@param checkpoints table
---@return table|nil
function RunLastPoint(run, checkpoints)
    local finish = Runs.Points(run, 'finish')[1]
    if finish then return finish end
    return checkpoints[#checkpoints]
end
