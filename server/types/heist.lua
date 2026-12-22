-- FILE: server/types/heist.lua
-- Baasha Studio — baasha_events — heist: robbers (team A) take the loot and escape, guards (team B)
-- stop them. Robbers win by escaping with at least half the loot before the timer.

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
---@param src number
local function objectiveVault(run, src, team)
    local vault = Runs.Points(run, 'vault')[1]
    if not vault then return end
    if team == 'a' then
        Runs.SetObjective(run, src, vault, { label = L('point.vault'), mode = 'default' })
        Runs.SetGoal(run, src, L('hud.free_hostage'))
    else
        Runs.SetObjective(run, src, vault, { label = L('point.vault'), mode = 'default' })
        Runs.SetGoal(run, src, L('hud.hold', { time = '—' }))
    end
end

---@param run table
---@param src number
local function objectiveLoot(run, src)
    local loot = Runs.Points(run, 'loot')
    run.lootState = run.lootState or {}
    for index = 1, #loot do
        if not run.lootState[index] then
            Runs.SetObjective(run, src, loot[index], {
                label = L('point.loot'), index = index, total = #loot, mode = 'default',
            })
            Runs.SetGoal(run, src, L('hud.loot', { current = tonumber(run.lootTaken) or 0, total = #loot }))
            return
        end
    end
    local escape = Runs.Points(run, 'escape')[1]
    if escape then
        Runs.SetObjective(run, src, escape, { label = L('point.escape'), mode = 'vehicle' })
    end
    Runs.SetGoal(run, src, L('hud.loot', { current = tonumber(run.lootTaken) or 0, total = #loot }))
end

function T.start(run)
    run.lootTaken = 0
    run.lootState = {}
    run.winner = nil
    run.lootTotal = #Runs.Points(run, 'loot')

    for index = 1, #run.order do
        local src = run.order[index]
        local p = Runs.Player(run, src)
        if p then
            local spawn = spawnOf(run, p.team, src) or Runs.Points(run, 'start')[1]
            if spawn then Runs.Teleport(run, src, spawn) end
            p.loot = 0
            p.progress = 0
            p.score = 0
            objectiveVault(run, src, p.team)
        end
    end
end

---@param run table
---@param team string
local function win(run, team)
    if run.winner then return end
    run.winner = team
    for src, p in pairs(run.players) do
        if p.team == team or (team == 'a' and p.team ~= 'b') then
            p.progress = 2
            Runs.Finished(run, src, { silent = true })
        end
    end
    Runs.Finish(run, 'finished')
end

function T.onAction(run, src, action, data)
    local p = Runs.Player(run, src)
    if not p then return end

    if action == 'vault' then
        if p.team == 'b' then return end
        local vault = Runs.Points(run, 'vault')[1]
        if not vault then return end
        if not Runs.Check(run, src, vault, { mode = 'default' }) then return end
        p.progress = math.max(tonumber(p.progress) or 0, 1)
        Runs.Notify(src, L('point.vault') .. ' ' .. L('common.confirm'), 'success')
        objectiveLoot(run, src)
    elseif action == 'loot' then
        if p.team == 'b' then return end
        if not Runs.Throttle(src, 'loot', 1500) then return end
        local index = math.floor(tonumber(data and data.index) or 0)
        local loot = Runs.Points(run, 'loot')
        local point = loot[index]
        if not point then return end
        if run.lootState[index] then
            return
        end
        if not Runs.Check(run, src, point, { mode = 'default' }) then return end

        run.lootState[index] = true
        run.lootTaken = (tonumber(run.lootTaken) or 0) + 1
        p.loot = (tonumber(p.loot) or 0) + 1
        p.score = p.loot * 100
        p.progress = 1
        Progress.AddMetric(src, 'loot', 1)
        Runs.Notify(src, L('hud.loot', { current = run.lootTaken, total = run.lootTotal }), 'success')

        if run.lootTaken >= run.lootTotal then
            for other, otherPlayer in pairs(run.players) do
                if otherPlayer.team ~= 'b' then objectiveLoot(run, other, otherPlayer) end
            end
        else
            objectiveLoot(run, src)
        end
    elseif action == 'escape' then
        if p.team == 'b' then return end
        local escape = Runs.Points(run, 'escape')[1]
        if not escape then return end
        if not Runs.Check(run, src, escape, { mode = 'vehicle' }) then return end
        if (tonumber(p.loot) or 0) < 1 then
            Runs.Notify(src, L('point.loot'), 'warning')
            return
        end
        if (tonumber(run.lootTaken) or 0) >= math.max(1, math.ceil(run.lootTotal / 2)) then
            win(run, 'a')
        else
            Runs.Notify(src, L('hud.loot', { current = run.lootTaken, total = run.lootTotal }), 'warning')
        end
    end
end

function T.tick(run)
    if NPCs then NPCs.Prune(run) end
    Runs.CombatTick(run, true)
    if run.winner then return end
    if (tonumber(run.endsMs) or 0) > 0 and GetGameTimer() >= run.endsMs then
        -- the timer runs out: no escape, the guards win
        win(run, 'b')
    end
end

function T.finish(run)
    local winner = run.winner
    local rows = {}
    for src, p in pairs(run.players) do
        local won = winner ~= nil and (p.team == winner)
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

EventTypes.SetHandler('heist', T)
return T
