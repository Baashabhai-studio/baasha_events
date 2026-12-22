-- FILE: server/types/survival.lua
-- Baasha Studio — baasha_events — survival: waves of NPC enemies. Leaving the arena gives a 5 second
-- warning, then you are out. Score = waves survived and kills.

local T = {}

---@param run table
---@return table|nil
local function arena(run)
    return Runs.Points(run, 'arena')[1]
end

--- Spawn one wave of enemies.
---@param run table
---@param wave number
local function spawnWave(run, wave)
    local points = Runs.Points(run, 'enemy')
    if #points == 0 then return end
    local wanted = math.min(#points, (tonumber(Config.Survival.enemiesBase) or 4) + wave - 1)
    local list = {}
    for index = 1, wanted do
        local point = points[((index + wave - 2) % #points) + 1]
        list[#list + 1] = {
            x = point.x + math.random(-600, 600) / 100.0,
            y = point.y + math.random(-600, 600) / 100.0,
            z = point.z,
            heading = point.heading,
        }
    end
    NPCs.SpawnEnemies(run, list, run.difficulty, {
        health = nil,
        accuracy = nil,
    })
    run.wave = wave
    run.waveState = 'active'
    for src in pairs(run.players) do
        Runs.SetGoal(run, src, L('hud.wave', { current = wave, total = tonumber(Config.Survival.waves) or 5 }))
    end
end

---@param run table
---@return number
local function aliveEnemies(run)
    local total = 0
    for _, entity in pairs(run.npcByNet or {}) do
        if entity and entity ~= 0 and DoesEntityExist(entity) and GetEntityHealth(entity) > 0 then
            total = total + 1
        end
    end
    return total
end

function T.start(run)
    local zone = arena(run)
    run.wave = 1
    run.waveState = 'active'
    run.survived = {}

    for index = 1, #run.order do
        local src = run.order[index]
        local p = Runs.Player(run, src)
        if p and zone then
            local radians = math.rad(tonumber(zone.heading) or 0.0)
            local rx, ry = math.cos(radians), math.sin(radians)
            Runs.Teleport(run, src, {
                x = zone.x + rx * ((index - 1) * 3.0),
                y = zone.y + ry * ((index - 1) * 3.0),
                z = zone.z,
                heading = zone.heading,
            })
            p.kills = 0
            p.score = 0
            p.waves = 0
            p.progress = 0
            Runs.SetObjective(run, src, { x = zone.x, y = zone.y, z = zone.z,
                radius = zone.radius, kind = 'arena' }, { label = L('point.arena'), mode = 'default' })
            Runs.SetGoal(run, src, L('hud.wave', { current = 1, total = tonumber(Config.Survival.waves) or 5 }))
        end
    end

    spawnWave(run, 1)
end

function T.onAction(run, src, action, data)
    local p = Runs.Player(run, src)
    if not p then return end
    if action == 'kill' then
        local netId = tonumber(data and data.netId) or 0
        if NPCs.Killed(run, src, netId) then
            p.kills = (tonumber(p.kills) or 0) + 1
            p.score = (tonumber(p.score) or 0) + 10
            p.progress = p.score
            Progress.AddMetric(src, 'kills', 1)
            Runs.SetGoal(run, src, L('hud.kills', { count = p.kills }))
        end
    end
end

function T.tick(run)
    if NPCs then NPCs.Prune(run) end
    Runs.CombatTick(run, false)
    local now = GetGameTimer()
    local zone = arena(run)
    if not zone then return end

    -- leaving the arena: 5 seconds of warning, then out
    local removed = {}
    for src, p in pairs(run.players) do
        local ped = GetPlayerPed(src)
        if ped and ped ~= 0 and not p.downed then
            local coords = GetEntityCoords(ped)
            local radius = tonumber(zone.radius) or 120.0
            if BE.Dist2D(coords, zone) > radius then
                p.outsideSince = tonumber(p.outsideSince) or now
                local left = math.max(0, 5 - math.floor((now - p.outsideSince) / 1000))
                Runs.SetGoal(run, src, L('hud.returns', { time = left }))
                if left <= 0 then removed[#removed + 1] = src end
            else
                p.outsideSince = nil
            end
        end
    end
    for index = 1, #removed do
        Runs.RemovePlayer(run, removed[index], nil, { silent = true })
        Runs.Notify(removed[index], L('hud.out'), 'warning')
    end

    if run.waveState == 'active' then
        if aliveEnemies(run) == 0 then
            -- wave cleared
            for src, p in pairs(run.players) do
                if not p.downed then
                    p.waves = (tonumber(p.waves) or 0) + 1
                    Progress.AddMetric(src, 'waves', 1)
                end
            end
            if (tonumber(run.wave) or 1) >= (tonumber(Config.Survival.waves) or 5) then
                for src, p in pairs(run.players) do
                    if not p.downed then Runs.Finished(run, src, { silent = true }) end
                end
                Runs.Finish(run, 'finished')
                return
            end
            run.waveState = 'gap'
            run.gapUntil = now + ((tonumber(Config.Survival.waveGap) or 12) * 1000)
            for src, p in pairs(run.players) do
                Runs.SetGoal(run, src, L('hud.returns', {
                    time = math.floor(((run.gapUntil or now) - now) / 1000),
                }))
            end
        end
    elseif run.waveState == 'gap' and now >= (tonumber(run.gapUntil) or 0) then
        spawnWave(run, (tonumber(run.wave) or 1) + 1)
        for src, p in pairs(run.players) do
            if p.downed then
                -- downed players come back with the next wave
                p.downed = false
                p.respawnAt = 0
            end
        end
    end
end

function T.finish(run)
    local total = tonumber(Config.Survival.waves) or 5
    local rows = {}
    for src, p in pairs(run.players) do
        local survived = (tonumber(p.waves) or 0) >= total
        rows[#rows + 1] = {
            src = src, name = p.name, team = p.team,
            timeMs = 0,
            score = ((tonumber(p.waves) or 0) * 1000) + (tonumber(p.kills) or 0) * 10,
            finished = survived,
            progress = tonumber(p.waves) or 0,
        }
    end
    table.sort(rows, function(a, b)
        if a.finished ~= b.finished then return a.finished end
        return (a.score or 0) > (b.score or 0)
    end)
    return rows
end

EventTypes.SetHandler('survival', T)
return T
