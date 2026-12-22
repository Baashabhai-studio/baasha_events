-- FILE: server/npcs.lua
-- Baasha Studio — baasha_events — enemy and hostage NPCs, spawned by the server in the run bucket.
-- The client that owns an NPC tasks it and reports the kill; the server checks that the victim
-- really is an NPC of that run.

NPCs = {}

--- How many event NPCs are alive in a run.
---@param run table
---@return number
function NPCs.Count(run)
    local total = 0
    for netId in pairs(run.npcByNet or {}) do
        local entity = run.npcByNet[netId]
        if entity and entity ~= 0 and DoesEntityExist(entity) then total = total + 1 end
    end
    return total
end

---@param run table
---@return boolean
function NPCs.AtCap(run)
    return NPCs.Count(run) >= (tonumber(Config.Combat.npcCap) or 25)
end

--- Spawn one NPC in the run bucket.
--- opts = { model, coords, heading, weapon, health, armour, accuracy, kind, hostile, invincible }
---@param run table
---@param opts table
---@return number entity, number netId
function NPCs.Spawn(run, opts)
    opts = type(opts) == 'table' and opts or {}
    if NPCs.AtCap(run) and opts.kind ~= 'hostage' then return 0, 0 end
    if not BE.ValidCoords(opts.coords) then return 0, 0 end

    local model = tostring(opts.model or 'g_m_y_lost_01')
    local hash = GetHashKey(model)

    local heading = tonumber(opts.heading) or tonumber(opts.coords.heading) or 0.0
    local entity = CreatePed(4, hash, opts.coords.x + 0.0, opts.coords.y + 0.0, opts.coords.z + 0.0,
        heading, true, true)
    if not entity or entity == 0 then return 0, 0 end

    local deadline = GetGameTimer() + 2000
    while not DoesEntityExist(entity) and GetGameTimer() < deadline do Wait(10) end
    if not DoesEntityExist(entity) then return 0, 0 end

    SetEntityRoutingBucket(entity, run.bucket)
    SetPedArmour(entity, math.floor(tonumber(opts.armour) or 0))

    local weapons = opts.weapons or (opts.weapon and { opts.weapon }) or nil
    if type(weapons) == 'table' then
        for index = 1, #weapons do
            local weaponHash = GetHashKey(weapons[index])
            GiveWeaponToPed(entity, weaponHash, (Config.Weapons and Config.Weapons.ammo) or 250, false, true)
        end
    end

    if opts.kind == 'hurt' or opts.kind == 'hostage' then
        SetPedCanRagdoll(entity, true)
    end

    local healthVal = math.floor(tonumber(opts.health) or 200)
    if opts.kind == 'hurt' then
        healthVal = 120
    end

    local netId = NetworkGetNetworkIdFromEntity(entity)
    run.npcByNet = run.npcByNet or {}
    run.npcByNet[netId] = entity
    Runs.Track(run, 'ped', entity)

    local payload = {
        netId = netId,
        kind = tostring(opts.kind or 'enemy'),
        hostile = opts.hostile ~= false and opts.kind ~= 'hurt' and opts.kind ~= 'hostage',
        accuracy = tonumber(opts.accuracy) or 30,
        health = healthVal,
        invincible = opts.invincible == true,
        clipset = opts.kind == 'hurt' and 'move_m@injured' or nil,
    }
    for src in pairs(run.players) do
        TriggerClientEvent('baasha_events:client:npc', src, payload)
    end
    return entity, netId
end

--- Spawn a group of enemies from the configured pool at a set of points.
---@param run table
---@param points table
---@param difficulty string|nil
---@param extra table|nil
---@return table spawned
function NPCs.SpawnEnemies(run, points, difficulty, extra)
    local spawned = {}
    if type(points) ~= 'table' or #points == 0 then return spawned end
    local tuning = (Config.NPCs.difficulty or {})[difficulty or run.difficulty] or Config.NPCs.difficulty.normal
    for index = 1, #points do
        if NPCs.AtCap(run) then break end
        local point = points[index]
        local pool = Config.NPCs.enemies or {}
        local entry = pool[((index - 1) % math.max(1, #pool)) + 1] or {}
        local entity = NPCs.Spawn(run, {
            model = entry.model,
            weapons = entry.weapons,
            coords = point,
            heading = point.heading,
            health = (tonumber(extra and extra.health) or tuning.health),
            armour = (tonumber(extra and extra.armour) or tuning.armour),
            accuracy = (tonumber(extra and extra.accuracy) or tuning.accuracy),
            kind = 'enemy',
            hostile = true,
        })
        if entity and entity ~= 0 then spawned[#spawned + 1] = entity end
    end
    return spawned
end

--- true when the entity/net id is an NPC of this run.
---@param run table
---@param netId number
---@return boolean, number|nil
function NPCs.IsEventNpc(run, netId)
    if type(run.npcByNet) ~= 'table' then return false, nil end
    local entity = run.npcByNet[netId]
    if not entity then return false, nil end
    if not DoesEntityExist(entity) then return false, nil end
    return true, entity
end

--- A kill reported by a client: the victim must be an NPC of this run.
---@param run table
---@param src number
---@param netId number
---@return boolean
function NPCs.Killed(run, src, netId)
    local ok, entity = NPCs.IsEventNpc(run, tonumber(netId) or 0)
    if not ok then return false end
    run.npcByNet[tonumber(netId) or 0] = nil
    if entity and DoesEntityExist(entity) then
        DeleteEntity(entity)
    end
    local p = Runs.Player(run, src)
    if p then
        p.kills = (tonumber(p.kills) or 0) + 1
        p.score = (tonumber(p.score) or 0) + 1
    end
    for playerSrc in pairs(run.players) do
        TriggerClientEvent('baasha_events:client:npcRemove', playerSrc, netId)
    end
    return true
end

--- Remove every NPC of a run.
---@param run table
function NPCs.Clear(run)
    if type(run.npcByNet) ~= 'table' then run.npcByNet = {} return end
    for netId, entity in pairs(run.npcByNet) do
        if entity and entity ~= 0 and DoesEntityExist(entity) then
            DeleteEntity(entity)
        end
        for src in pairs(run.players) do
            TriggerClientEvent('baasha_events:client:npcRemove', src, netId)
        end
    end
    run.npcByNet = {}
end

--- Delete NPCs that are far away from every player of the run (the cap is small on purpose).
--- Runs at most every 10 seconds.
---@param run table
function NPCs.Prune(run)
    if type(run.npcByNet) ~= 'table' then return end
    local now = GetGameTimer()
    if now - (tonumber(run.lastPrune) or 0) < 10000 then return end
    run.lastPrune = now
    local players = {}
    for src in pairs(run.players) do
        local ped = GetPlayerPed(src)
        if ped and ped ~= 0 then
            local coords = GetEntityCoords(ped)
            players[#players + 1] = { x = coords.x, y = coords.y, z = coords.z }
        end
    end
    if #players == 0 then return end

    local limit = tonumber(Config.Combat.despawnDistance) or 220.0
    for netId, entity in pairs(run.npcByNet) do
        if not entity or entity == 0 or not DoesEntityExist(entity) then
            run.npcByNet[netId] = nil
        else
            local coords = GetEntityCoords(entity)
            local nearest = 99999.0
            for index = 1, #players do
                local distance = BE.Dist(coords, players[index])
                if distance < nearest then nearest = distance end
            end
            if nearest > limit then
                run.npcByNet[netId] = nil
                DeleteEntity(entity)
                for src in pairs(run.players) do
                    TriggerClientEvent('baasha_events:client:npcRemove', src, netId)
                end
            end
        end
    end
end
