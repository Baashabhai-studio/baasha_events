-- FILE: server/types/save_npc.lua
-- Baasha Studio — baasha_events — save the runner: teams of 1-4, a hurt NPC hides at a random spot,
-- the hint circle shrinks, carry the NPC to the hospital. First team wins.

local T = {}

---@param run table
---@return table|nil
local function areaPoint(run)
    return Runs.Points(run, 'area')[1] or Runs.Points(run, 'start')[1]
end

---@param run table
---@param team string
---@return table|nil
local function teamSpawn(run, team)
    local list = Teams.Spawns(run, team)
    return list[1]
end

---@param run table
---@param src number
local function sendHint(run, src)
    local p = Runs.Player(run, src)
    local area = areaPoint(run)
    if not p or not area then return end
    if p.carrying then
        local hospital = Runs.Points(run, 'hospital')[1]
        if hospital then
            Runs.SetObjective(run, src, hospital, { label = L('point.hospital'), mode = 'vehicle' })
            Runs.SetGoal(run, src, L('hud.carry'))
        end
        return
    end
    Runs.SetObjective(run, src, {
        x = area.x, y = area.y, z = area.z,
        radius = tonumber(run.hintRadius) or 300.0,
        kind = 'area',
    }, { label = L('point.area'), mode = 'default' })
    Runs.SetGoal(run, src, L('hud.find_hint'))
end

function T.start(run)
    run.teamNpc = {}
    run.hintRadius = tonumber((areaPoint(run) or {}).radius) or 300.0
    run.hintTimer = os.time()
    run.winner = nil

    local spots = Runs.Points(run, 'npc')
    local pool = {}
    for index = 1, #spots do pool[index] = index end
    BE.Shuffle(pool)

    local teams = Teams.Enabled(run) and Teams.Keys() or { 'a' }
    local used = {}
    for index = 1, #teams do
        local team = teams[index]
        local spotIndex = nil
        for poolIndex = 1, #pool do
            if not used[pool[poolIndex]] then spotIndex = pool[poolIndex] break end
        end
        spotIndex = spotIndex or pool[((index - 1) % math.max(1, #pool)) + 1]
        used[spotIndex] = true
        local spot = spots[spotIndex]
        if spot then
            local model = BE.RandomOf((Config.NPCs.hurt or {}).models) or 'a_m_y_business_01'
            local entity = NPCs.Spawn(run, {
                model = model,
                coords = { x = spot.x + 0.5, y = spot.y + 0.5, z = spot.z, heading = spot.heading },
                heading = spot.heading,
                health = 120,
                armour = 0,
                kind = 'hurt',
                hostile = false,
            })
            run.teamNpc[team] = entity
            run.teamNpcSpot = run.teamNpcSpot or {}
            run.teamNpcSpot[team] = spot
        end
    end

    for index = 1, #run.order do
        local src = run.order[index]
        local p = Runs.Player(run, src)
        if p then
            local spawn = teamSpawn(run, p.team) or Runs.Points(run, 'start')[1]
            if spawn then Runs.Teleport(run, src, spawn) end
            p.carrying = false
            p.found = false
            p.progress = 0
            sendHint(run, src)
        end
    end
end

--- The hurt NPC of a player's team.
---@param run table
---@param src number
---@return number
local function ownNpc(run, src)
    local p = Runs.Player(run, src)
    local team = (p and p.team) or 'a'
    return tonumber((run.teamNpc or {})[team]) or 0
end

function T.onAction(run, src, action, data)
    local p = Runs.Player(run, src)
    if not p then return end

    if action == 'find_npc' then
        if p.carrying then return end
        if not Runs.Throttle(src, 'find_npc', 1000) then return end
        local npc = ownNpc(run, src)
        if npc == 0 or not DoesEntityExist(npc) then return end
        local npcCoords = GetEntityCoords(npc)
        local ok = Runs.Check(run, src, { x = npcCoords.x, y = npcCoords.y, z = npcCoords.z },
            { distance = 12.0, speed = 'foot', mode = 'default' })
        if not ok then return end

        p.carrying = true
        p.carryingNpc = npc
        TriggerClientEvent('baasha_events:client:carry', src, {
            netId = NetworkGetNetworkIdFromEntity(npc), active = true,
        })
        p.found = true
        p.progress = 1
        Runs.Notify(src, L('hud.carry'), 'success')
        Progress.AddMetric(src, 'carried', 1)
        sendHint(run, src)
    elseif action == 'deliver_patient' then
        if not p.carrying then return end
        local hospital = Runs.Points(run, 'hospital')[1]
        if not hospital then return end
        if not Runs.Check(run, src, hospital, {
            distance = tonumber(Config.SaveNPC.hospitalRadius) or 12.0, speed = 'car', mode = 'vehicle',
        }) then
            return
        end

        run.winner = p.team or 'a'
        p.carrying = false
        p.progress = 2
        TriggerClientEvent('baasha_events:client:carry', src, { active = false })
        for other, otherPlayer in pairs(run.players) do
            if otherPlayer.team == run.winner then
                Runs.Finished(run, other, { silent = true })
            end
        end
        Runs.Finish(run, 'finished')
    end
end

function T.tick(run)
    run.hintTimer = tonumber(run.hintTimer) or os.time()
    if os.time() - run.hintTimer >= 30 then
        run.hintTimer = os.time()
        run.hintRadius = math.max(30.0, (tonumber(run.hintRadius) or 300.0) - 18.0)
        for src in pairs(run.players) do sendHint(run, src) end
    end

    -- the carried NPC follows its carrier (the client plays the carry animation)
    for src, p in pairs(run.players) do
        if p.carrying and p.carryingNpc and DoesEntityExist(p.carryingNpc) then
            local ped = GetPlayerPed(src)
            if ped and ped ~= 0 then
                local coords = GetEntityCoords(ped)
                SetEntityCoords(p.carryingNpc, coords.x, coords.y, coords.z, false, false, false, false)
            end
        end
    end
end

--- A player left the run: drop the carried NPC animation on the client.
---@param run table
---@param src number
function T.leave(run, src)
    TriggerClientEvent('baasha_events:client:carry', src, { active = false })
end

function T.finish(run)
    local rows = Runs.ResultsBy(run, 'score')
    -- the winning team first, the others by progress
    table.sort(rows, function(a, b)
        local aWin = run.winner and a.team == run.winner
        local bWin = run.winner and b.team == run.winner
        if aWin ~= bWin then return aWin == true end
        return (a.progress or 0) > (b.progress or 0)
    end)
    -- players who delivered get a real finish
    for index = 1, #rows do
        local row = rows[index]
        if run.winner and row.team == run.winner then row.finished = true end
        local p = Runs.Player(run, row.src)
        if p and p.progress >= 2 then row.finished = true end
    end
    return rows
end

EventTypes.SetHandler('save_npc', T)
return T
