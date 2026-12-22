-- FILE: server/types/rescue_fire.lua
-- Baasha Studio — baasha_events — rescue: NPC enemies guard a hostage. Clear them (or sneak past),
-- free the hostage and bring them to the extraction. Co-op.

local T = {}

---@param run table
local function spawnEnemies(run)
    local points = Runs.Points(run, 'enemy')
    NPCs.SpawnEnemies(run, points, run.difficulty)
end

function T.start(run)
    local start = Runs.Points(run, 'start')[1]
    local hostagePoint = Runs.Points(run, 'hostage')[1]
    run.hostageFreed = false
    run.carrier = nil
    run.extracted = false

    for index = 1, #run.order do
        local src = run.order[index]
        local p = Runs.Player(run, src)
        if p and start then
            local radians = math.rad(tonumber(start.heading) or 0.0)
            local rx, ry = math.cos(radians), math.sin(radians)
            Runs.Teleport(run, src, {
                x = start.x + rx * ((index - 1) * 2.0),
                y = start.y + ry * ((index - 1) * 2.0),
                z = start.z,
                heading = start.heading,
            })
            p.kills = 0
            p.score = 0
            p.progress = 0
            if hostagePoint then
                Runs.SetObjective(run, src, hostagePoint, { label = L('point.hostage'), mode = 'default' })
            end
            Runs.SetGoal(run, src, L('hud.free_hostage'))
        end
    end

    if hostagePoint then
        local model = BE.RandomOf((Config.NPCs.hostage or {}).models) or 'a_m_y_business_01'
        local hostage = NPCs.Spawn(run, {
            model = model,
            coords = { x = hostagePoint.x, y = hostagePoint.y, z = hostagePoint.z, heading = hostagePoint.heading },
            heading = hostagePoint.heading,
            health = 200,
            armour = 0,
            kind = 'hostage',
            hostile = false,
            invincible = true,
        })
        run.hostage = hostage
    end

    spawnEnemies(run)
end

---@param run table
local function finishSuccess(run)
    if run.extracted then return end
    run.extracted = true
    for src, p in pairs(run.players) do
        p.progress = math.max(tonumber(p.progress) or 0, 2)
        Runs.Finished(run, src, { silent = true })
    end
    Runs.Finish(run, 'finished')
end

function T.onAction(run, src, action, data)
    local p = Runs.Player(run, src)
    if not p then return end

    if action == 'kill' then
        local netId = tonumber(data and data.netId) or 0
        if NPCs.Killed(run, src, netId) then
            p.kills = (tonumber(p.kills) or 0) + 1
            p.score = (tonumber(p.score) or 0) + 25
            Progress.AddMetric(src, 'kills', 1)
            Runs.SetGoal(run, src, L('hud.kills', { count = p.kills }))
        end
    elseif action == 'free' then
        if run.hostageFreed then return end
        if not Runs.Throttle(src, 'free', 1000) then return end
        local hostage = tonumber(run.hostage) or 0
        if hostage == 0 or not DoesEntityExist(hostage) then
            -- the hostage is already free: use the hostage point as the reference
            local point = Runs.Points(run, 'hostage')[1]
            if not point then return end
            if not Runs.Check(run, src, point, { distance = 8.0, speed = 'foot', mode = 'default' }) then return end
        else
            local coords = GetEntityCoords(hostage)
            if not Runs.Check(run, src, { x = coords.x, y = coords.y, z = coords.z },
                { distance = 8.0, speed = 'foot', mode = 'default' }) then
                return
            end
        end

        run.hostageFreed = true
        run.carrier = src
        p.carrying = true
        p.progress = 1
        Progress.AddMetric(src, 'rescues', 1)
        Runs.Notify(src, L('hud.carry'), 'success')
        local extract = Runs.Points(run, 'extract')[1]
        if extract then
            Runs.SetObjective(run, src, extract, { label = L('point.extract'), mode = 'vehicle' })
        end
        Runs.SetGoal(run, src, L('hud.carry'))
    elseif action == 'extract' then
        if not run.hostageFreed then
            Runs.Notify(src, L('hud.free_hostage'), 'warning')
            return
        end
        local extract = Runs.Points(run, 'extract')[1]
        if not extract then return end
        if not Runs.Check(run, src, extract, { distance = 20.0, speed = 'car', mode = 'vehicle' }) then return end
        p.progress = 2
        finishSuccess(run)
    end
end

function T.tick(run)
    if NPCs then NPCs.Prune(run) end
    Runs.CombatTick(run, false)

    local carrier = Runs.Player(run, tonumber(run.carrier) or 0)
    local hostage = tonumber(run.hostage) or 0
    if carrier and carrier.carrying and hostage ~= 0 and DoesEntityExist(hostage) then
        local ped = GetPlayerPed(run.carrier)
        if ped and ped ~= 0 then
            local coords = GetEntityCoords(ped)
            SetEntityCoords(hostage, coords.x, coords.y, coords.z, false, false, false, false)
        end
    end
end

function T.finish(run)
    local rows = {}
    for src, p in pairs(run.players) do
        local won = run.extracted == true
        rows[#rows + 1] = {
            src = src, name = p.name, team = p.team,
            timeMs = 0, score = tonumber(p.score) or 0,
            finished = won, progress = won and 2 or (tonumber(p.progress) or 0),
        }
    end
    table.sort(rows, function(a, b)
        if a.finished ~= b.finished then return a.finished end
        return (a.score or 0) > (b.score or 0)
    end)
    return rows
end

EventTypes.SetHandler('rescue_fire', T)
return T
