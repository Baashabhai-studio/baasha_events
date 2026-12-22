-- FILE: server/types/convoy.lua
-- Baasha Studio — baasha_events — convoy: team A drives the armoured van along the route, team B
-- attacks it. Defenders win if the van reaches the destination with health left.

local T = {}

---@param run table
---@param team string
---@param src number
---@return table|nil
local function spawnOf(run, team, src)
    local list = Teams.Spawns(run, team)
    if #list == 0 then return nil end
    local index = 1
    for position = 1, #run.order do
        if run.order[position] == src then index = position end
    end
    return Teams.Spawn(run, team, index)
end

---@param run table
---@return table|nil
local function destination(run)
    return Runs.Points(run, 'dest')[1]
end

---@param run table
---@param point table|nil
local function objectives(run, point)
    if not point then return end
    for src, p in pairs(run.players) do
        if p.team == 'b' then
            Runs.SetObjective(run, src, point, { label = L('point.attack'), mode = 'default' })
            Runs.SetGoal(run, src, L('hud.van', { health = 100 }))
        else
            Runs.SetObjective(run, src, point, { label = L('point.route'), mode = 'vehicle' })
            Runs.SetGoal(run, src, L('hud.van', { health = 100 }))
        end
    end
end

function T.start(run)
    run.van = 0
    run.winner = nil

    local start = Runs.Points(run, 'start')[1]
    local model = run.settings.vehicle or 'stockade'
    local van = 0
    if start then
        van = Runs.SpawnVehicle(run, model, start, { heading = start.heading, plate = 'EVENT' })
        if van ~= 0 then
            run.van = van
        end
    end

    local seat = -1
    for index = 1, #run.order do
        local src = run.order[index]
        local p = Runs.Player(run, src)
        if p then
            p.score = 0
            p.progress = 0
            if p.team == 'b' then
                local spawn = spawnOf(run, 'b', src) or Runs.Points(run, 'attack')[1]
                if spawn then Runs.Teleport(run, src, spawn) end
            else
                if van ~= 0 and seat >= -4 then
                    local spawn = start or Runs.Points(run, 'start')[1]
                    if spawn then Runs.Teleport(run, src, spawn, { vehicle = van, seat = seat }) end
                    seat = seat - 1
                    if Bridge.Keys.IsSupported() then
                        Bridge.Keys.GiveKeys(src, GetVehicleNumberPlateText(van))
                    end
                else
                    local spawn = spawnOf(run, 'a', src) or start
                    if spawn then Runs.Teleport(run, src, spawn) end
                end
            end
        end
    end

    local route = Runs.Points(run, 'route')
    objectives(run, route[1] or destination(run))
end

---@param run table
---@param team string
local function win(run, team)
    if run.winner then return end
    run.winner = team
    for src, p in pairs(run.players) do
        if p.team == team then
            p.progress = 2
            Runs.Finished(run, src, { silent = true })
        end
    end
    Runs.Finish(run, 'finished')
end

function T.onAction(run, src, action, data)
    local p = Runs.Player(run, src)
    if not p or p.team == 'b' then return end
    if action == 'reach' then
        local dest = destination(run)
        if not dest then return end
        if not Runs.Check(run, src, dest, { distance = 30.0, speed = 'car', mode = 'vehicle' }) then return end
        win(run, 'a')
    end
end

function T.tick(run)
    if NPCs then NPCs.Prune(run) end
    Runs.CombatTick(run, true)
    if run.winner then return end

    local van = tonumber(run.van) or 0
    if van == 0 or not DoesEntityExist(van) then
        win(run, 'b')
        return
    end
    local health = GetEntityHealth(van)
    if health <= 0 then
        win(run, 'b')
        return
    end

    local healthPercent = math.max(0, math.min(100, math.floor((health / 1000.0) * 100)))
    for src in pairs(run.players) do
        Runs.SetGoal(run, src, L('hud.van', { health = healthPercent }))
    end

    local dest = destination(run)
    if dest then
        local vanCoords = GetEntityCoords(van)
        if BE.Dist2D(vanCoords, dest) <= 30.0 then
            win(run, 'a')
            return
        end

        -- move the route objective along as the van passes each route point
        local route = Runs.Points(run, 'route')
        run.routeIndex = tonumber(run.routeIndex) or 1
        local current = route[run.routeIndex]
        if current and BE.Dist2D(vanCoords, current) <= 55.0 then
            run.routeIndex = math.min(#route + 1, run.routeIndex + 1)
            objectives(run, route[run.routeIndex] or dest)
        end
    end
end

function T.finish(run)
    local winner = run.winner or 'b'
    local rows = {}
    for src, p in pairs(run.players) do
        local won = p.team == winner
        rows[#rows + 1] = {
            src = src, name = p.name, team = p.team,
            timeMs = 0, score = won and 100 or (tonumber(p.score) or 0),
            finished = won, progress = won and 2 or 0,
        }
    end
    table.sort(rows, function(a, b)
        if a.finished ~= b.finished then return a.finished end
        return tostring(a.name) < tostring(b.name)
    end)
    return rows
end

EventTypes.SetHandler('convoy', T)
return T
