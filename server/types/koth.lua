-- FILE: server/types/koth.lua
-- Baasha Studio — baasha_events — king of the hill: the team with the most players inside the zone
-- scores one point per second. First to the target score, or the most at the timer, wins.

local T = {}

---@param run table
---@return table|nil
local function zone(run)
    return Runs.Points(run, 'zone')[1] or Runs.Points(run, 'arena')[1]
end

---@param run table
---@param team string
---@param src number
---@return table|nil
local function teamSpawn(run, team, src)
    local list = Teams.Spawns(run, team)
    if #list == 0 then return nil end
    local index = 1
    for position = 1, #run.order do
        if run.order[position] == src then index = position end
    end
    return Teams.Spawn(run, team, index)
end

function T.start(run)
    run.teamScores = { a = 0, b = 0 }
    for index = 1, #run.order do
        local src = run.order[index]
        local p = Runs.Player(run, src)
        if p then
            local spawn = teamSpawn(run, p.team, src)
            if spawn then Runs.Teleport(run, src, spawn) end
            p.score = 0
            p.progress = 0
            Runs.SetGoal(run, src, L('hud.zone', { score = 0 }))
            local z = zone(run)
            if z then
                Runs.SetObjective(run, src, { x = z.x, y = z.y, z = z.z, radius = z.radius,
                    kind = 'zone' }, { label = L('point.zone'), mode = 'default' })
            end
        end
    end
end

function T.onAction(run, src, action, data)
    if action == 'respawn' then
        local p = Runs.Player(run, src)
        if not p then return end
        local spawn = teamSpawn(run, p.team, src)
        if spawn then Runs.Teleport(run, src, spawn) end
    elseif action == 'kill' then
        -- a player downing another player: count it for the scoreboard
        local p = Runs.Player(run, src)
        if p then
            p.kills = (tonumber(p.kills) or 0) + 1
            Runs.AddScore(run, src, 1)
        end
    end
end

function T.tick(run, left)
    local z = zone(run)
    if not z then return end
    local radius = tonumber(z.radius) or tonumber(Config.Koth.zoneRadius) or 25.0
    local inside = { a = 0, b = 0 }
    for src, p in pairs(run.players) do
        local ped = GetPlayerPed(src)
        if ped and ped ~= 0 and not p.finished then
            local coords = GetEntityCoords(ped)
            if BE.Dist2D(coords, z) <= radius then
                p.inZone = true
                if p.team == 'a' or p.team == 'b' then inside[p.team] = inside[p.team] + 1 end
            else
                p.inZone = false
            end
        end
    end

    if inside.a > inside.b then
        Teams.AddScore(run, 'a', tonumber(Config.Koth.scorePerSecond) or 1)
    elseif inside.b > inside.a then
        Teams.AddScore(run, 'b', tonumber(Config.Koth.scorePerSecond) or 1)
    end

    local target = tonumber(Config.Koth.targetScore) or 300
    local best = math.max(Teams.Score(run, 'a'), Teams.Score(run, 'b'))
    if best >= target then
        for src, p in pairs(run.players) do
            local teamScore = Teams.Score(run, p.team)
            p.score = teamScore
            if teamScore == best then
                Runs.Finished(run, src, { silent = true })
            else
                p.progress = teamScore
            end
        end
        Runs.Finish(run, 'finished')
    end

    Runs.CombatTick(run, true)
end

function T.finish(run)
    local best = math.max(Teams.Score(run, 'a'), Teams.Score(run, 'b'))
    local rows = {}
    for src, p in pairs(run.players) do
        local teamScore = Teams.Score(run, p.team)
        rows[#rows + 1] = {
            src = src,
            name = p.name,
            team = p.team,
            timeMs = 0,
            score = teamScore,
            finished = teamScore == best,
            progress = teamScore,
        }
    end
    table.sort(rows, function(a, b)
        if a.finished ~= b.finished then return a.finished end
        if a.score ~= b.score then return a.score > b.score end
        return tostring(a.name) < tostring(b.name)
    end)
    return rows
end

EventTypes.SetHandler('koth', T)
return T
