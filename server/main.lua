-- FILE: server/main.lua
-- Baasha Studio — baasha_events — the run state machine: notice -> starting -> running -> ending.
-- The server decides everything, the client only reports.

Runs = {
    list = {},
    bySrc = {},
    seq = 0,
    states = {},          -- [src] = { dead = bool|nil, at = ms }   reported by the client
    cooldowns = {},       -- [src] = { [key] = ms }
}

-- ════════════════════════════════════════════════════════════════════════════
-- SMALL HELPERS
-- ════════════════════════════════════════════════════════════════════════════

--- An admin-changeable setting (DB overrides Config).
---@param key string
---@return any
function Runs.Setting(key)
    local fallback = (Config.SettingsDefaults or {})[key]
    if DB and DB.ready then return DB.SettingsGet(key, fallback) end
    return fallback
end

--- Short console line on a state change.
---@param run table
---@param state string
function Runs.Log(run, state)
    print(('^3[baasha_events]^7 run %s "%s" %s -> %s (%d players, bucket %d)'):format(
        tostring(run.id), tostring(run.name), tostring(run.state), tostring(state),
        Runs.PlayerCount(run), tonumber(run.bucket) or 0))
end

---@param src number
---@param message string
---@param kind string|nil
function Runs.Notify(src, message, kind)
    Bridge.Notify.Notify(src, tostring(message), kind or 'info', 5000)
end

---@param message string
---@param kind string|nil
function Runs.Broadcast(message, kind)
    Bridge.Notify.Notify(-1, tostring(message), kind or 'info', 5000)
end

---@param run table
---@return number
function Runs.PlayerCount(run)
    return run and BE.Count(run.players) or 0
end

---@param src number
---@return table|nil run, table|nil player
function Runs.GetRunOf(src)
    local id = Runs.bySrc[src]
    if not id then return nil end
    return Runs.list[id]
end

---@param src number
---@return boolean
function Runs.IsInEvent(src)
    return Runs.bySrc[src] ~= nil
end

---@param run table
---@param src number
---@return table|nil
function Runs.Player(run, src)
    if type(run) ~= 'table' or type(run.players) ~= 'table' then return nil end
    return run.players[src]
end

--- True at most once per key per player per interval.
---@param src number
---@param key string
---@param ms number
---@return boolean
function Runs.Throttle(src, key, ms)
    local now = GetGameTimer()
    local bucket = Runs.cooldowns[src]
    if not bucket then
        bucket = {}
        Runs.cooldowns[src] = bucket
    end
    local last = bucket[key]
    if last and (now - last) < (tonumber(ms) or 1000) then return false end
    bucket[key] = now
    return true
end

--- The current player state report (dead?), nil when the client never reported.
---@param src number
---@return boolean|nil
function Runs.IsDead(src)
    local state = Runs.states[src]
    if not state then return nil end
    if (GetGameTimer() - (tonumber(state.at) or 0)) > 30000 then return nil end  -- stale: unsure, allow
    return state.dead == true
end

-- ════════════════════════════════════════════════════════════════════════════
-- GLOBAL STATE FOR OTHER SCRIPTS (the showcase banner reads this)
-- ════════════════════════════════════════════════════════════════════════════

function Runs.PushState()
    local anyNotice, anyRunning = false, false
    local running = {}
    local nextInfo = nil

    for _, run in pairs(Runs.list) do
        if run.state == 'notice' or run.state == 'starting' then
            anyNotice = true
            if not nextInfo or run.startsAt < nextInfo.startsAt then
                nextInfo = {
                    label = run.name,
                    difficulty = run.difficulty,
                    startsAt = math.floor(run.startsAt or os.time()),
                }
            end
        elseif run.state == 'running' then
            anyRunning = true
            running[#running + 1] = { label = run.name, players = Runs.PlayerCount(run) }
        end
    end

    if not nextInfo and Scheduler and type(Scheduler.NextInfo) == 'function' then
        nextInfo = Scheduler.NextInfo()
    end

    local state = 'idle'
    if anyRunning then state = 'running'
    elseif anyNotice then state = 'notice' end

    GlobalState.baashaEvents = {
        state = state,
        next = nextInfo,
        running = running,
    }
end

-- ════════════════════════════════════════════════════════════════════════════
-- BUCKETS
-- ════════════════════════════════════════════════════════════════════════════

local function freeBucket()
    local range = Config.BucketRange or { min = 7000, max = 7099 }
    local used = {}
    for _, run in pairs(Runs.list) do
        if run.bucket then used[run.bucket] = true end
    end
    for bucket = range.min, range.max do
        if not used[bucket] then return bucket end
    end
    return nil
end

---@return number
function Runs.ActiveCount()
    local total = 0
    for _, run in pairs(Runs.list) do
        if run.state ~= 'idle' then total = total + 1 end
    end
    return total
end

-- ════════════════════════════════════════════════════════════════════════════
-- SAVED PLAYER STATE
-- ════════════════════════════════════════════════════════════════════════════

--- Save where the player is, so they can be put back exactly (health, armour, bucket included).
---@param src number
---@return table|nil
function Runs.SaveState(src)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return nil end
    local coords = GetEntityCoords(ped)
    return {
        x = coords.x + 0.0,
        y = coords.y + 0.0,
        z = coords.z + 0.0,
        heading = GetEntityHeading(ped) + 0.0,
        health = GetEntityHealth(ped),
        armour = GetPedArmour(ped),
        bucket = GetPlayerRoutingBucket(src),
    }
end

--- Put a player back exactly where they were before the event.
---@param src number
---@param saved table
function Runs.RestoreState(src, saved)
    if type(saved) ~= 'table' or not BE.ValidCoords(saved) then return end
    SetPlayerRoutingBucket(src, tonumber(saved.bucket) or 0)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return end
    SetEntityCoords(ped, saved.x + 0.0, saved.y + 0.0, saved.z + 0.0, false, false, false, false)
    SetEntityHeading(ped, tonumber(saved.heading) or 0.0)
    local health = math.max(101, math.min(200, math.floor(tonumber(saved.health) or 200)))
    SetPedArmour(ped, math.max(0, math.min(100, math.floor(tonumber(saved.armour) or 0))))
    TriggerClientEvent('baasha_events:client:returned', src, { health = health })
end

-- ════════════════════════════════════════════════════════════════════════════
-- ENTITIES
-- ════════════════════════════════════════════════════════════════════════════

--- Track an entity so it is removed when the run ends.
---@param run table
---@param kind string 'vehicle' | 'ped' | 'object'
---@param entity number
---@return number entity
function Runs.Track(run, kind, entity)
    if not entity or entity == 0 then return entity end
    run.entities = run.entities or { vehicle = {}, ped = {}, object = {} }
    local list = run.entities[kind] or {}
    run.entities[kind] = list
    list[#list + 1] = entity
    return entity
end

---@param run table
---@param kind string
---@return table
function Runs.Entities(run, kind)
    run.entities = run.entities or { vehicle = {}, ped = {}, object = {} }
    run.entities[kind] = run.entities[kind] or {}
    return run.entities[kind]
end

--- Remove every entity of a run (vehicles, NPCs, props).
---@param run table
function Runs.CleanupEntities(run)
    if type(run.entities) ~= 'table' then return end
    for kind, list in pairs(run.entities) do
        for index = 1, #list do
            local entity = list[index]
            if entity and entity ~= 0 and DoesEntityExist(entity) then
                DeleteEntity(entity)
            end
        end
    end
    run.entities = { vehicle = {}, ped = {}, object = {} }
end

--- Spawn a vehicle in the run bucket.
---@param run table
---@param model string
---@param point table
---@param opts table|nil { heading, plate, trailer }
---@return number vehicle
function Runs.SpawnVehicle(run, model, point, opts)
    opts = type(opts) == 'table' and opts or {}
    if not BE.ValidCoords(point) then return 0 end
    local hash = GetHashKey(model)

    local heading = tonumber(opts.heading) or tonumber(point.heading) or 0.0
    local vehicle = CreateVehicle(hash, point.x + 0.0, point.y + 0.0, point.z + 0.0, heading, true, true)
    if not vehicle or vehicle == 0 then return 0 end

    local deadline = GetGameTimer() + 2000
    while not DoesEntityExist(vehicle) and GetGameTimer() < deadline do Wait(10) end
    if not DoesEntityExist(vehicle) then return 0 end

    SetEntityRoutingBucket(vehicle, run.bucket)
    SetVehicleNumberPlateText(vehicle, opts.plate or 'EVENT')
    SetVehicleDirtLevel(vehicle, 0.0)
    Runs.Track(run, 'vehicle', vehicle)

    local trailerNet = nil
    if opts.trailerModel then
        local trailer = Runs.SpawnVehicle(run, opts.trailerModel, { x = point.x, y = point.y, z = point.z },
            { heading = heading, plate = 'EVENT', track = true })
        if trailer ~= 0 then
            trailerNet = NetworkGetNetworkIdFromEntity(trailer)
        end
    end

    local netId = NetworkGetNetworkIdFromEntity(vehicle)
    for src in pairs(run.players) do
        TriggerClientEvent('baasha_events:client:vehicleSetup', src, {
            netId = netId,
            ground = not opts.water,
            trailerNet = trailerNet,
        })
    end

    return vehicle
end

--- Put one player at a point (and optionally in a vehicle seat).
---@param run table
---@param src number
---@param point table
---@param opts table|nil { vehicle, seat }
function Runs.Teleport(run, src, point, opts)
    opts = type(opts) == 'table' and opts or {}
    if not BE.ValidCoords(point) then return end
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return end
    SetPlayerRoutingBucket(src, run.bucket)
    local vehicle = tonumber(opts.vehicle) or 0
    if vehicle ~= 0 and DoesEntityExist(vehicle) then
        local seat = tonumber(opts.seat) or -1
        SetPedIntoVehicle(ped, vehicle, seat)
        return
    end
    local x = point.x + (tonumber(opts.dx) or 0.0)
    local y = point.y + (tonumber(opts.dy) or 0.0)
    local z = point.z + (tonumber(opts.dz) or 0.0)
    SetEntityCoords(ped, x, y, z, false, false, false, false)
    SetEntityHeading(ped, tonumber(point.heading) or 0.0)
    local p = Runs.Player(run, src)
    if p then p.lastReport = nil end
end

--- The points of a kind in order.
---@param run table
---@param kind string
---@return table
function Runs.Points(run, kind)
    return EventTypes.OfKind(run.points, kind)
end

--- The first point of a kind.
---@param run table
---@param kind string
---@return table|nil
function Runs.FirstPoint(run, kind)
    local list = Runs.Points(run, kind)
    return list[1], #list
end

-- ════════════════════════════════════════════════════════════════════════════
-- OBJECTIVE AND HUD
-- ════════════════════════════════════════════════════════════════════════════

--- Send the next objective to one player (marker, blip, distance).
---@param run table
---@param src number
---@param point table|nil
---@param opts table|nil
function Runs.SetObjective(run, src, point, opts)
    opts = type(opts) == 'table' and opts or {}
    if not point then
        Runs.ClearObjective(src)
        return
    end
    TriggerClientEvent('baasha_events:client:objective', src, {
        runId = run.id,
        kind = tostring(point.kind or 'checkpoint'),
        label = opts.label or L('point.' .. tostring(point.kind or 'checkpoint')),
        x = point.x + 0.0, y = point.y + 0.0, z = point.z + 0.0,
        heading = tonumber(point.heading) or 0.0,
        radius = tonumber(point.radius) or 0.0,
        height = tonumber(point.height) or 0.0,
        index = tonumber(opts.index) or 0,
        total = tonumber(opts.total) or 0,
        mode = opts.mode or 'default',
        colour = opts.colour,
        showBlip = opts.showBlip ~= false,
    })
end

---@param src number
function Runs.ClearObjective(src)
    TriggerClientEvent('baasha_events:client:objective', src, nil)
end

--- Set the goal line of a player's HUD and refresh it.
---@param run table
---@param src number
---@param text string
function Runs.SetGoal(run, src, text)
    local p = Runs.Player(run, src)
    if not p then return end
    p.goal = tostring(text)
    Runs.HudNow(run, src)
end

--- One HUD payload for one player.
---@param run table
---@param src number
---@param timeLeft number|nil
---@return table
function Runs.HudPayload(run, src, timeLeft)
    local p = Runs.Player(run, src)
    local rank, total = 1, Runs.PlayerCount(run)
    if total > 1 then
        rank = Runs.RankOf(run, src) or 1
    end
    local teamLine, scoreA, scoreB = nil, 0, 0
    if run.settings.teams and run.teamScores then
        scoreA = tonumber(run.teamScores.a) or 0
        scoreB = tonumber(run.teamScores.b) or 0
        teamLine = L('hud.team', { a = scoreA, b = scoreB })
    end
    return {
        runId = run.id,
        name = run.name,
        difficulty = run.difficulty,
        timeLeft = math.max(0, math.floor(tonumber(timeLeft) or 0)),
        goal = (p and p.goal) or L('hud.get_ready'),
        rank = rank,
        total = total,
        rankText = L('hud.position', { place = BE.Ordinal(rank), total = total }),
        team = p and p.team or nil,
        teamName = (p and p.team) and ((Config.Teams.names or {})[p.team == 'a' and 1 or 2]) or nil,
        teamLine = teamLine,
        scoreA = scoreA,
        scoreB = scoreB,
        combat = run.combat == true,
    }
end

--- Push the HUD to every player of a run.
---@param run table
---@param timeLeft number|nil
function Runs.HudNow(run, timeLeft)
    if run.state ~= 'running' and run.state ~= 'starting' then return end
    local left = timeLeft or math.max(0, math.ceil(((tonumber(run.endsMs) or 0) - GetGameTimer()) / 1000))
    for src in pairs(run.players) do
        TriggerClientEvent('baasha_events:client:hud', src, Runs.HudPayload(run, src, left))
    end
end

--- The position of a player in the standings (1 = first).
---@param run table
---@param src number
---@return number|nil
function Runs.RankOf(run, src)
    local rows = Runs.Standings(run)
    for index = 1, #rows do
        if rows[index].src == src then return index end
    end
    return nil
end

--- Every player, best first (finished players by time, then score, then progress).
---@param run table
---@return table
function Runs.Standings(run)
    local rows = {}
    for playerSrc, p in pairs(run.players) do
        rows[#rows + 1] = {
            src = playerSrc,
            name = p.name,
            team = p.team,
            finished = p.finished == true,
            timeMs = tonumber(p.timeMs) or 0,
            score = tonumber(p.score) or 0,
            progress = tonumber(p.progress) or 0,
        }
    end
    table.sort(rows, function(a, b)
        if a.finished ~= b.finished then return a.finished end
        if a.finished and a.timeMs ~= b.timeMs and a.timeMs > 0 and b.timeMs > 0 then return a.timeMs < b.timeMs end
        if a.score ~= b.score then return a.score > b.score end
        if a.progress ~= b.progress then return a.progress > b.progress end
        return tostring(a.name) < tostring(b.name)
    end)
    return rows
end

--- Add score to a player and refresh the HUD.
---@param run table
---@param src number
---@param amount number
function Runs.AddScore(run, src, amount)
    local p = Runs.Player(run, src)
    if not p then return end
    p.score = (tonumber(p.score) or 0) + (tonumber(amount) or 0)
    Runs.HudNow(run)
end

--- Mark a player as finished (place and time are computed at the end).
---@param run table
---@param src number
---@param opts table|nil { silent, message }
function Runs.Finished(run, src, opts)
    opts = type(opts) == 'table' and opts or {}
    local p = Runs.Player(run, src)
    if not p or p.finished then return end
    p.finished = true
    p.timeMs = GetGameTimer() - (run.startedMs or GetGameTimer())
    p.finishedAt = os.time()
    Runs.ClearObjective(src)
    Runs.SetGoal(run, src, opts.goal or L('results.finished'))
    if not opts.silent then
        Runs.Notify(src, opts.message or L('results.finished'), 'success')
    end
end

--- Generic result list builder.
--- modes: 'score' (highest first), 'time' (finished first, fastest), 'progress' (highest first)
---@param run table
---@param mode string|nil
---@return table
function Runs.ResultsBy(run, mode)
    local rows = {}
    for src, p in pairs(run.players) do
        rows[#rows + 1] = {
            src = src,
            name = p.name,
            team = p.team,
            timeMs = math.floor(tonumber(p.timeMs) or 0),
            score = math.floor(tonumber(p.score) or 0),
            finished = p.finished == true or ((mode or 'score') == 'score' and p.dnf ~= true),
            progress = math.floor(tonumber(p.progress) or 0),
            carry = math.floor(tonumber(p.carrying) or 0),
        }
    end
    local chosen = mode or 'score'
    table.sort(rows, function(a, b)
        if chosen == 'time' then
            if a.finished ~= b.finished then return a.finished end
            if a.finished and b.finished then return a.timeMs < b.timeMs end
            if a.progress ~= b.progress then return a.progress > b.progress end
            return a.timeMs < b.timeMs
        end
        if a.finished ~= b.finished then return a.finished end
        if a.score ~= b.score then return a.score > b.score end
        if a.progress ~= b.progress then return a.progress > b.progress end
        if a.timeMs > 0 and b.timeMs > 0 and a.timeMs ~= b.timeMs then return a.timeMs < b.timeMs end
        return tostring(a.name) < tostring(b.name)
    end)
    return rows
end

--- Remove a random entry from a list and return it (and its index).
---@param list table
---@param exclude table|nil
---@return any, number
function Runs.TakeRandom(list, exclude)
    if type(list) ~= 'table' or #list == 0 then return nil, 0 end
    local pool = {}
    for index = 1, #list do
        if not exclude or not exclude[index] then pool[#pool + 1] = index end
    end
    if #pool == 0 then
        for index = 1, #list do pool[#pool + 1] = index end
    end
    local pick = pool[math.random(1, #pool)]
    return list[pick], pick
end

-- ════════════════════════════════════════════════════════════════════════════
-- SECURITY CHECKS
-- ════════════════════════════════════════════════════════════════════════════

---@param run table
---@param src number
---@param label string
---@param detail table|nil
function Runs.BadReport(run, src, label, detail)
    local p = Runs.Player(run, src)
    if not p then return end
    p.badReports = (tonumber(p.badReports) or 0) + 1
    BE.Debug(('bad report %s from %s (%d)'):format(tostring(label), tostring(src), p.badReports))
    if p.badReports >= (Config.BadReportsBeforeFlag or 3) then
        local details = type(detail) == 'table' and detail or {}
        details.runId = run.id
        details.report = label
        Bridge.Security.Flag(src, 'event_checkpoint', details)
        Runs.Kick(run, src, 'flagged')
    end
end

--- Check that the player really is at the objective.
--- opts: { distance, speed, mode }
---@param run table
---@param src number
---@param target table
---@param opts table|nil
---@return boolean, string|nil
function Runs.Check(run, src, target, opts)
    opts = type(opts) == 'table' and opts or {}
    local p = Runs.Player(run, src)
    if not p then return false, 'not_in_event' end
    if not BE.ValidCoords(target) then return false, 'bad_target' end

    local coords = Bridge.Security.GetCoords(src)
    if type(coords) ~= 'vector3' and type(coords) ~= 'table' then
        -- the server does not know where the player is yet: do not punish an honest report
        return true
    end

    local mode = opts.mode or 'default'
    local allowed = tonumber(opts.distance) or (Config.SpotDistance[mode] or Config.SpotDistance.default)
    local distance = BE.Dist(coords, target)
    if distance > allowed then
        Runs.BadReport(run, src, 'too_far', { distance = BE.Round(distance, 1), allowed = allowed })
        return false, 'too_far'
    end

    -- impossible travel since the last accepted report (straight line over the max speed)
    local now = GetGameTimer()
    local last = p.lastReport
    local speed = tonumber(Config.MaxSpeed[opts.speed or 'car']) or Config.MaxSpeed.car
    if last and last.at then
        local moved = BE.Dist(coords, last.coords)
        local elapsed = math.max(0.001, (now - last.at) / 1000.0)
        if moved > 2.0 and (moved / elapsed) > (speed * (Config.SpeedTolerance or 1.4)) then
            Runs.BadReport(run, src, 'speed', {
                moved = BE.Round(moved, 1),
                seconds = BE.Round(elapsed, 2),
                speed = BE.Round(moved / elapsed, 1),
            })
            return false, 'too_fast'
        end
    end

    p.lastReport = {
        at = now,
        coords = { x = coords.x + 0.0, y = coords.y + 0.0, z = coords.z + 0.0 },
    }
    return true, nil
end

-- ════════════════════════════════════════════════════════════════════════════
-- JOI
-- ════════════════════════════════════════════════════════════════════════════

--- Why this player cannot join (nil when they can).
---@param run table
---@param src number
---@return string|nil
function Runs.JoinBlocked(run, src)
    if not Bridge.Framework.IsLoaded(src) then return 'not_loaded' end
    if Runs.IsInEvent(src) then return 'already_in_event' end
    if run.state ~= 'notice' and run.state ~= 'starting' then return 'started' end
    if Runs.PlayerCount(run) >= (tonumber(run.settings.maxPlayers) or 16) then return 'event_full' end
    if run.test and not (run.testSrc == src) then return 'not_allowed' end

    local job = Bridge.Jobs.GetJob(src)
    local jobName = type(job) == 'table' and tostring(job.name or '') or ''
    local onDuty = type(job) == 'table' and job.onDuty == true

    local allowedJobs = run.settings.allowedJobs
    if type(allowedJobs) == 'table' and #allowedJobs > 0 then
        local found = false
        for index = 1, #allowedJobs do
            if allowedJobs[index] == jobName then found = true break end
        end
        if not found then return 'job_blocked' end
    end
    local blockedJobs = run.settings.blockedJobs
    if type(blockedJobs) == 'table' then
        for index = 1, #blockedJobs do
            if blockedJobs[index] == jobName then return 'job_blocked' end
        end
    end

    if not run.settings.allowDutyServices then
        local police = Bridge.Jobs.IsPolice(src, true)
        if police then return 'duty' end
        if jobName == 'ambulance' and onDuty then return 'duty' end
    end

    if Runs.IsDead(src) == true then return 'dead' end
    return nil
end

---@param runId string|number
---@param src number
---@param teamPref string|nil
---@return boolean, string|nil
function Runs.Join(runId, src, teamPref)
    local run = Runs.list[tostring(runId)]
    if not run then return false, 'event_gone' end
    if not Runs.Throttle(src, 'join', Config.JoinRateLimit.perMs) then return false, 'busy' end

    local blocked = Runs.JoinBlocked(run, src)
    if blocked then return false, blocked end

    local saved = Runs.SaveState(src)
    if not saved then return false, 'not_loaded' end

    local name = Bridge.Framework.GetName(src)
    local data = Bridge.Framework.GetPlayerData(src)
    local license = type(data) == 'table' and tostring(data.license or data.identifier or '') or ''
    if license == '' then license = tostring(Bridge.Framework.GetLicense(src) or '') end
    if license == '' then return false, 'not_loaded' end

    local team = Teams and Teams.Assign(run, src, teamPref) or nil

    run.players[src] = {
        src = src,
        license = license,
        name = tostring(name or 'Unknown'),
        team = team,
        joinedAt = os.time(),
        saved = saved,
        score = 0,
        progress = 0,
        finished = false,
        data = {},
    }
    run.order[#run.order + 1] = src
    Runs.bySrc[src] = run.id
    local player = Player(src)
    if player then player.state.baashaEvent = run.id end

    if Progress and not run.test then Progress.Joined(src) end
    Runs.Notify(src, L('errors.joined', { name = run.name }), 'success')
    Runs.HudNow(run)
    Runs.PushState()
    return true, nil
end

--- Remove a player from their run, put them back and tell them.
---@param run table
---@param src number
---@param reason string|nil
---@param opts table|nil { silent, disconnected }
function Runs.RemovePlayer(run, src, reason, opts)
    opts = type(opts) == 'table' and opts or {}
    local p = Runs.Player(run, src)
    if not p then return end

    local handler = EventTypes.Handler(run.typeId)
    if handler and type(handler.leave) == 'function' then
        pcall(handler.leave, run, src)
    end

    run.players[src] = nil
    for index = #run.order, 1, -1 do
        if run.order[index] == src then table.remove(run.order, index) end
    end
    if Runs.bySrc[src] == run.id then Runs.bySrc[src] = nil end

    if opts.disconnected then
        if BE.ValidCoords(p.saved) then DB.ReturnSet(p.license, p.saved) end
    else
        Runs.RestoreState(src, p.saved)
        TriggerClientEvent('baasha_events:client:stop', src, { runId = run.id })
        TriggerClientEvent('baasha_events:client:hudHide', src)
        TriggerClientEvent('baasha_events:client:objective', src, nil)
        if not opts.silent then
            if reason and reason ~= '' then
                Runs.Notify(src, L('errors.' .. reason), 'error')
            else
                Runs.Notify(src, L('errors.left'), 'info')
            end
        end
    end

    if Player(src) then Player(src).state.baashaEvent = nil end
    Runs.PushState()
end

--- Remove a player for cheating or breaking the rules.
---@param run table
---@param src number
---@param reason string
function Runs.Kick(run, src, reason)
    Runs.RemovePlayer(run, src, reason == 'flagged' and 'kicked' or reason, {})
end

--- A player leaves on their own.
---@param src number
---@return boolean, string|nil
function Runs.Leave(src)
    local run = Runs.GetRunOf(src)
    if not run then return false, 'not_in_event' end
    Runs.RemovePlayer(run, src, nil, {})
    return true, nil
end

--- Combat modes: downed players are not dead. They are marked down, respawn at the team spawn
--- after a few seconds, or are out of the run in survival and rescue.
---@param run table
---@param allowRespawn boolean
function Runs.CombatTick(run, allowRespawn)
    local now = GetGameTimer()
    local out = {}
    for src, p in pairs(run.players) do
        local ped = GetPlayerPed(src)
        if ped and ped ~= 0 then
            if p.downed then
                if now >= (tonumber(p.respawnAt) or 0) then
                    p.downed = false
                    if allowRespawn then
                        local spawn = Teams.Spawn(run, p.team, 1) or Runs.Points(run, 'start')[1]
                        if spawn then
                            Runs.Teleport(run, src, spawn)
                            SetPedArmour(ped, 100)
                            TriggerClientEvent('baasha_events:client:respawn', src, {
                                x = spawn.x, y = spawn.y, z = spawn.z, heading = spawn.heading,
                            })
                        end
                        if EventWeapons then EventWeapons.Give(run, src) end
                        Runs.Notify(src, L('hud.get_ready'), 'info')
                    else
                        out[#out + 1] = src
                    end
                end
            else
                local health = GetEntityHealth(ped)
                if health <= 0 or health < (tonumber(Config.Combat.downedHealth) or 105) then
                    p.downed = true
                    p.respawnAt = now + ((tonumber(Config.Teams.respawnSeconds) or 8) * 1000)
                    if health > 0 then
                        TriggerClientEvent('baasha_events:client:setHealth', src, math.max(101, health))
                    end
                    Runs.Notify(src, L('hud.out'), 'warning')
                    TriggerClientEvent('baasha_events:client:downed', src)
                    Runs.HudNow(run)
                end
            end
        end
    end
    for index = 1, #out do
        Runs.RemovePlayer(run, out[index], nil, { silent = true })
        Runs.Notify(out[index], L('hud.out'), 'warning')
    end
end

-- ════════════════════════════════════════════════════════════════════════════
-- CREATE AND START
-- ════════════════════════════════════════════════════════════════════════════

--- Merge the type defaults with the saved definition settings.
---@param def table
---@return table
function Runs.SettingsOf(def)
    local settings = EventTypes.Settings(tostring(def.type or ''))
    if type(def.settings) == 'table' then
        for key, value in pairs(def.settings) do settings[key] = value end
    end
    return settings
end

--- Create a run in the notice phase.
--- opts: { admin, test, src, notice }
---@param def table
---@param opts table|nil
---@return table|nil, string|nil
function Runs.Create(def, opts)
    opts = type(opts) == 'table' and opts or {}
    if type(def) ~= 'table' or not EventTypes.Get(tostring(def.type or '')) then return nil, 'unknown_type' end
    if Runs.ActiveCount() >= tonumber(Runs.Setting('maxParallel')) then return nil, 'too_many_runs' end

    local ok, err = EventTypes.ValidatePoints(def.type, def.points)
    if not ok then return nil, err end

    local bucket = freeBucket()
    if not bucket then return nil, 'too_many_runs' end

    Runs.seq = Runs.seq + 1
    local id = ('%d-%d'):format(Runs.seq, os.time() % 100000)

    local settings = Runs.SettingsOf(def)
    local typeDef = EventTypes.Get(def.type)
    local run = {
        id = id,
        defId = tonumber(def.id) or 0,
        typeId = tostring(def.type),
        name = tostring(def.name or tostring(def.type)),
        difficulty = tostring(def.difficulty or typeDef.difficulty),
        combat = typeDef.combat == true,
        settings = settings,
        points = BE.CopyPoints(def.points),
        state = 'notice',
        bucket = bucket,
        players = {},
        order = {},
        entities = { vehicle = {}, ped = {}, object = {} },
        teamScores = { a = 0, b = 0 },
        startedAt = os.time(),
        startsAt = os.time() + (tonumber(opts.notice) or tonumber(Runs.Setting('notice')) or 120),
        admin = opts.admin == true,
        test = opts.test == true,
        testSrc = opts.src,
        createdAt = os.time(),
    }
    run.endsMs = 0
    run.meta = {}

    if run.test then
        run.startsAt = os.time()
        run.name = run.name .. ' (test)'
    end

    Runs.list[id] = run
    Runs.Log(run, 'notice')

    if not run.test then
        Runs.BroadcastNotice(run)
    end

    if opts.src then
        -- an admin start or a test: the admin joins right away
        Runs.Join(run.id, opts.src, nil)
    end

    Runs.PushState()

    -- the notice timer
    CreateThread(function()
        while Runs.list[id] == run and run.state == 'notice' do
            if os.time() >= run.startsAt then break end
            Wait(250)
        end
        if Runs.list[id] ~= run or run.state ~= 'notice' then return end
        Runs.Begin(run)
    end)

    return run, nil
end

--- The notice card and pill for every player (muted players are skipped).
---@param run table
function Runs.BroadcastNotice(run)
    local online = Bridge.Framework.GetLoadedPlayers()
    if type(online) ~= 'table' or #online == 0 then return end
    for index = 1, #online do
        local src = online[index]
        if type(src) == 'number' then
            -- muted players are tracked on the client, so everyone gets the message and hides it there
            TriggerClientEvent('baasha_events:client:notice', src, {
                runId = run.id,
                name = run.name,
                difficulty = run.difficulty,
                icon = EventTypes.Get(run.typeId).icon,
                line = L('type.' .. run.typeId .. '.line'),
                reward = Runs.RewardLine(run),
                joined = Runs.PlayerCount(run),
                max = tonumber(run.settings.maxPlayers) or 16,
                seconds = math.max(0, run.startsAt - os.time()),
                teams = run.settings.teams == true,
                key = tostring(Config.JoinKey or 'F7'),
                startsAt = run.startsAt,
            })
            if PhoneApp then PhoneApp.Notice(src, run) end
        end
    end
end

--- A short reward line for the notice and the panel.
---@param run table
---@return string
function Runs.RewardLine(run)
    local rewards = Config.Rewards[run.difficulty] or Config.Rewards.normal
    local first = type(rewards) == 'table' and rewards[1] or nil
    if type(first) ~= 'table' then return L('reward.none') end
    local parts = {}
    for index = 1, #first do
        local entry = first[index]
        if entry.type == 'money' then
            parts[#parts + 1] = L('reward.money', {
                currency = Config.Currency or '$',
                amount = BE.Comma(entry.amount or 0),
            })
        elseif entry.type == 'xp' then
            parts[#parts + 1] = L('reward.xp', { amount = entry.amount or 0 })
        elseif entry.type == 'item' then
            parts[#parts + 1] = L('reward.item', { count = entry.count or 1, item = entry.name or 'item' })
        end
    end
    return table.concat(parts, ' + ')
end

--- Put everyone in and call the type's start.
---@param run table
function Runs.Begin(run)
    if run.state ~= 'notice' then return end
    local count = Runs.PlayerCount(run)
    local minimum = tonumber(run.settings.minPlayers) or 1
    if not run.test and count < minimum then
        Runs.Cancel(run, 'not_enough_players')
        return
    end
    if count == 0 then
        Runs.Cancel(run, 'not_enough_players')
        return
    end

    run.state = 'starting'
    Runs.Log(run, 'starting')

    local handler = EventTypes.Handler(run.typeId)
    if not handler or type(handler.start) ~= 'function' then
        print(('^1[baasha_events]^7 no server handler for type "%s"^7'):format(tostring(run.typeId)))
        Runs.Cancel(run, 'something_wrong')
        return
    end

    run.startedMs = GetGameTimer()
    local limit = tonumber(run.settings.timeLimit) or 600
    run.endsMs = run.startedMs + limit * 1000
    run.endsAt = os.time() + limit

    local ok, err = pcall(handler.start, run)
    if not ok then
        print(('^1[baasha_events]^7 start failed for "%s": %s^7'):format(tostring(run.typeId), tostring(err)))
        Runs.Cancel(run, 'something_wrong')
        return
    end

    for src, p in pairs(run.players) do
        TriggerClientEvent('baasha_events:client:start', src, {
            runId = run.id,
            type = run.typeId,
            name = run.name,
            difficulty = run.difficulty,
            timeLimit = limit,
            teams = run.settings.teams == true,
            team = p.team,
            combat = run.combat == true,
            mode = run.raceMode or run.settings.mode,
            settings = {
                laps = tonumber(run.settings.laps) or 1,
                mode = run.raceMode or run.settings.mode,
            },
        })
        if run.combat and EventWeapons then EventWeapons.Give(run, src) end
        Runs.HudNow(run)
    end

    run.state = 'running'
    Runs.Log(run, 'running')
    Runs.PushState()
    if Discord then Discord.AnnounceStarted(run) end
end

-- ════════════════════════════════════════════════════════════════════════════
-- END OF A RUN
-- ════════════════════════════════════════════════════════════════════════════

local function cleanupRun(run)
    Runs.CleanupEntities(run)
    if NPCs then NPCs.Clear(run) end
    run.state = 'idle'
    Runs.list[run.id] = nil
    for src in pairs(run.players) do
        if Runs.bySrc[src] == run.id then Runs.bySrc[src] = nil end
    end
    Runs.PushState()
end

--- Stop a run, pay nobody, put everyone back.
---@param run table
---@param reason string|nil
function Runs.Stop(run, reason)
    if not run or run.state == 'idle' or run.state == 'ending' then return end
    run.state = 'ending'
    Runs.Log(run, 'ending (stop)')

    for src in pairs(run.players) do
        TriggerClientEvent('baasha_events:client:stop', src, { runId = run.id, reason = reason })
        TriggerClientEvent('baasha_events:client:hudHide', src)
        TriggerClientEvent('baasha_events:client:objective', src, nil)
        if EventWeapons then EventWeapons.Clear(src) end
    end
    for src, p in pairs(run.players) do
        Runs.RestoreState(src, p.saved)
        if Player(src) then Player(src).state.baashaEvent = nil end
        Runs.Notify(src, L('errors.event_cancelled'), 'info')
        if Runs.bySrc[src] == run.id then Runs.bySrc[src] = nil end   -- 2026-12-22: else the player could never join another event
    end
    run.players = {}
    run.order = {}
    cleanupRun(run)
end

--- Cancel a run in the notice phase (nobody was moved yet).
---@param run table
---@param reason string
function Runs.Cancel(run, reason)
    if not run or run.state == 'idle' then return end
    Runs.Log(run, 'cancelled')
    local waiting = {}
    for src in pairs(run.players) do waiting[#waiting + 1] = src end
    for index = 1, #waiting do
        Runs.RemovePlayer(run, waiting[index], reason, { silent = false })
    end
    Bridge.Notify.Notify(-1, L('errors.' .. tostring(reason)), 'warning', 6000)
    run.state = 'idle'
    Runs.list[run.id] = nil
    Runs.PushState()
end

--- Build the ordered result list from the type handler (or the standings).
---@param run table
---@return table
function Runs.Results(run)
    local handler = EventTypes.Handler(run.typeId)
    local results = nil
    if handler and type(handler.finish) == 'function' then
        local ok, value = pcall(handler.finish, run)
        if ok and type(value) == 'table' then results = value end
        if not ok then print(('^1[baasha_events]^7 finish failed for "%s": %s^7'):format(tostring(run.typeId), tostring(value))) end
    end

    if type(results) ~= 'table' or #results == 0 then
        results = {}
        local standings = Runs.Standings(run)
        for index = 1, #standings do
            local row = standings[index]
            results[#results + 1] = {
                src = row.src,
                place = index,
                timeMs = row.timeMs,
                score = row.score,
                team = row.team,
                name = row.name,
                finished = row.finished,
            }
        end
    end

    -- normalise every row and give a place
    local seen = {}
    local cleaned = {}
    for index = 1, #results do
        local row = results[index]
        if type(row) == 'table' and row.src and not seen[row.src] then
            seen[row.src] = true
            local p = Runs.Player(run, row.src)
            if p then
                cleaned[#cleaned + 1] = {
                    src = row.src,
                    place = tonumber(row.place) or (#cleaned + 1),
                    timeMs = math.floor(tonumber(row.timeMs) or (tonumber(p.timeMs) or 0)),
                    score = math.floor(tonumber(row.score) or (tonumber(p.score) or 0)),
                    team = row.team or p.team,
                    name = tostring(row.name or p.name or 'Unknown'),
                    license = p.license,
                    finished = row.finished ~= false,
                }
            end
        end
    end
    for index = 1, #cleaned do cleaned[index].place = index end
    return cleaned
end

--- End a run, pay the standings and show the results.
---@param run table
---@param reason string|nil 'time' | 'admin' | 'finished'
function Runs.Finish(run, reason)
    if not run or run.state == 'ending' or run.state == 'idle' then return end
    if run.state == 'notice' then
        Runs.Cancel(run, 'not_enough_players')
        return
    end
    run.state = 'ending'
    Runs.Log(run, 'ending')

    local results = Runs.Results(run)
    run.results = results

    local paid = {}
    if Rewards and not run.test then
        local ok, value = pcall(Rewards.PayRun, run, results)
        if ok and type(value) == 'table' then paid = value end
        if not ok then print(('^1[baasha_events]^7 reward failed: %s^7'):format(tostring(value))) end
    end

    if Progress and not run.test then
        local ok, value = pcall(Progress.RunFinished, run, results)
        if not ok then print(('^1[baasha_events]^7 progress failed: %s^7'):format(tostring(value))) end
    end

    -- the results screen
    local top = {}
    for index = 1, math.min(5, #results) do
        local row = results[index]
        local seconds = row.timeMs > 0 and (row.timeMs / 1000.0) or 0
        top[#top + 1] = {
            name = row.name,
            place = row.place,
            detail = seconds > 0 and BE.FormatTime(seconds) or tostring(row.score or ''),
            score = row.score,
            team = row.team,
        }
    end

    for src, p in pairs(run.players) do
        local mine = nil
        for index = 1, #results do
            if results[index].src == src then mine = results[index] break end
        end
        local summary = paid[src] or {}
        TriggerClientEvent('baasha_events:client:results', src, {
            name = run.name,
            difficulty = run.difficulty,
            place = mine and mine.place or 0,
            total = #results,
            timeMs = mine and mine.timeMs or 0,
            time = mine and (mine.timeMs > 0 and BE.FormatTime(mine.timeMs / 1000.0) or '') or '',
            score = mine and mine.score or 0,
            team = p.team,
            xp = tonumber(summary.xp) or 0,
            reward = summary.text or L('reward.none'),
            capped = summary.capped == true,
            top = top,
            seconds = tonumber(Runs.Setting('resultsSeconds')) or 8,
            level = summary.level,
        })
        TriggerClientEvent('baasha_events:client:hudHide', src)
        TriggerClientEvent('baasha_events:client:objective', src, nil)
    end

    if Discord and not run.test then
        local ok, value = pcall(Discord.Results, run, results)
        if not ok then print(('^1[baasha_events]^7 discord results failed: %s^7'):format(tostring(value))) end
    end

    -- database rows
    if not run.test then
        local season = DB.Season()
        local rows = {}
        for index = 1, #results do
            local row = results[index]
            rows[#rows + 1] = {
                run_id = run.id, def_id = run.defId, type = run.typeId,
                license = row.license, char_name = row.name, place = row.place, team = row.team or '',
                time_ms = row.timeMs, score = row.score,
                reward = (paid[row.src] and paid[row.src].list) or {},
                xp = (paid[row.src] and paid[row.src].xp) or 0,
                season = (season and season.number) or 1,
            }
        end
        DB.ResultsInsert(rows)
    end

    TriggerEvent('baasha_events:finished', run.id, run.typeId, results)

    -- let the results screen sit, then put everybody back
    local waitMs = ((tonumber(Runs.Setting('resultsSeconds')) or 8) + 1) * 1000
    for src in pairs(run.players) do
        TriggerClientEvent('baasha_events:client:fade', src, true)
    end
    SetTimeout(waitMs, function()
        if not Runs.list[run.id] then return end
        for src, p in pairs(run.players) do
            Runs.RestoreState(src, p.saved)
            if EventWeapons then EventWeapons.Clear(src) end
            if Player(src) then Player(src).state.baashaEvent = nil end
            TriggerClientEvent('baasha_events:client:fade', src, false)
            if Runs.bySrc[src] == run.id then Runs.bySrc[src] = nil end   -- 2026-12-22: else the player could never join another event
        end
        run.players = {}
        run.order = {}
        cleanupRun(run)
        Runs.Log(run, 'idle')
    end)
end

-- ════════════════════════════════════════════════════════════════════════════
-- THE ONE ACTION EVENT (validated and rate limited here)
-- ════════════════════════════════════════════════════════════════════════════

RegisterNetEvent('baasha_events:server:action', function(runId, action, data)
    local src = source
    if not src or src <= 0 then return end
    if type(action) ~= 'string' or #action > 32 then return end
    if not Bridge.Security.RateLimit(src, 'event_action', Config.ActionRateLimit.maxCalls, Config.ActionRateLimit.perMs) then
        return
    end

    local run = Runs.list[tostring(runId)]
    if not run then return end
    if Runs.bySrc[src] ~= run.id then return end
    if run.state ~= 'running' and run.state ~= 'starting' then return end

    local handler = EventTypes.Handler(run.typeId)
    if not handler or type(handler.onAction) ~= 'function' then return end

    local ok, err = pcall(handler.onAction, run, src, action, type(data) == 'table' and data or {})
    if not ok then
        print(('^1[baasha_events]^7 action "%s" failed for "%s": %s^7'):format(action, tostring(run.typeId), tostring(err)))
    end
end)

RegisterNetEvent('baasha_events:server:join', function(runId, teamPref)
    local src = source
    if not src or src <= 0 then return end
    if not Bridge.Security.RateLimit(src, 'event_join', Config.JoinRateLimit.maxCalls, Config.JoinRateLimit.perMs) then return end
    local team = nil
    if teamPref == 'a' or teamPref == 'b' then team = teamPref end
    local ok, err = Runs.Join(runId, src, team)
    if not ok then
        Runs.Notify(src, L('errors.' .. tostring(err)), 'error')
    end
end)

RegisterNetEvent('baasha_events:server:leave', function()
    local src = source
    if not src or src <= 0 then return end
    local ok, err = Runs.Leave(src)
    if not ok then Runs.Notify(src, L('errors.' .. tostring(err)), 'error') end
end)

--- The client reports whether its ped is dead (used for the join check).
RegisterNetEvent('baasha_events:server:state', function(dead)
    local src = source
    if not src or src <= 0 then return end
    Runs.states[src] = { dead = dead == true, at = GetGameTimer() }
end)

-- ════════════════════════════════════════════════════════════════════════════
-- OTHER RESOURCES
-- ════════════════════════════════════════════════════════════════════════════

exports('IsInEvent', function(src)
    return Runs.IsInEvent(tonumber(src) or 0)
end)

exports('GetRunOf', function(src)
    local run = Runs.GetRunOf(tonumber(src) or 0)
    if not run then return nil end
    return {
        id = run.id,
        type = run.typeId,
        name = run.name,
        difficulty = run.difficulty,
        players = Runs.PlayerCount(run),
        startedAt = run.startedAt,
    }
end)

exports('StartEvent', function(defId)
    local def = DB.DefGet(tonumber(defId) or 0)
    if not def then return false, 'event_gone' end
    local run, err = Runs.Create(def, { admin = true })
    if not run then return false, tostring(err or 'start_failed') end
    return true, run.id
end)

exports('GetNextEvent', function()
    return GlobalState.baashaEvents and GlobalState.baashaEvents.next or Scheduler.NextInfo()
end)

exports('AddXP', function(src, amount, reason)
    if Progress then return Progress.AddXP(tonumber(src) or 0, tonumber(amount) or 0, tostring(reason or 'export')) end
    return 0
end)

-- ════════════════════════════════════════════════════════════════════════════
-- CONNECTIONS AND DISCONNECTIONS
-- ════════════════════════════════════════════════════════════════════════════

local function onDropped(src)
    Runs.states[src] = nil
    Runs.cooldowns[src] = nil
    local run = Runs.GetRunOf(src)
    if run then
        Runs.RemovePlayer(run, src, nil, { disconnected = true, silent = true })
    end
    if Progress then Progress.Unload(src) end
    if Playtime then Playtime.Unload(src) end
end

AddEventHandler('playerDropped', function()
    onDropped(source)
end)

Bridge.On('playerLoaded', function(src)
    if not src or src <= 0 then return end
    if Playtime then Playtime.Loaded(src) end
    if Progress then Progress.Loaded(src) end

    -- put a player who dropped during a run back where they were (kept for 1 hour)
    local data = Bridge.Framework.GetPlayerData(src)
    local license = type(data) == 'table' and tostring(data.license or data.identifier or '') or ''
    if license ~= '' then
        local coords = DB.ReturnGet(license)
        if coords then
            CreateThread(function()
                Wait(4000)
                if not GetPlayerPed(src) or GetPlayerPed(src) == 0 then return end
                SetEntityCoords(GetPlayerPed(src), coords.x + 0.0, coords.y + 0.0, coords.z + 0.0, false, false, false, false)
                Runs.Notify(src, L('errors.reconnect_return'), 'info')
                DB.ReturnClear(license)
            end)
        end
    end
end)

-- ════════════════════════════════════════════════════════════════════════════
-- THE ONE SECOND ENGINE
-- ════════════════════════════════════════════════════════════════════════════

function Runs.Engine()
    while true do
        Wait(1000)
        local now = GetGameTimer()
        for _, run in pairs(Runs.list) do
            if run.state == 'running' then
                local left = math.max(0, math.ceil(((tonumber(run.endsMs) or 0) - now) / 1000))
                if (tonumber(run.endsMs) or 0) > 0 and now >= run.endsMs then
                    Runs.Finish(run, 'time')
                else
                    local handler = EventTypes.Handler(run.typeId)
                    if handler and type(handler.tick) == 'function' then
                        local ok, err = pcall(handler.tick, run, left)
                        if not ok then
                            print(('^1[baasha_events]^7 tick failed for "%s": %s^7'):format(tostring(run.typeId), tostring(err)))
                        end
                    end
                    Runs.HudNow(run, left)
                end
            end
        end
    end
end

-- ════════════════════════════════════════════════════════════════════════════
-- BOOT AND SHUTDOWN
-- ════════════════════════════════════════════════════════════════════════════

function Runs.Boot()
    if not DB.Wait(20000) then
        print('^1[baasha_events]^7 database is not ready, events stay off.^7')
        return
    end
    GlobalState.baashaEvents = { state = 'idle', next = nil, running = {} }
    CreateThread(Runs.Engine)
    if Scheduler then Scheduler.Boot() end
    if Playtime then Playtime.Boot() end
    if Progress then Progress.Boot() end
    if PhoneApp then PhoneApp.Register() end
    if Discord then Discord.Boot() end
    Runs.PushState()
    print('^2[baasha_events]^7 ready, framework: ' .. tostring(Bridge.Framework.GetFrameworkName()))
end

AddEventHandler('onResourceStart', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    CreateThread(Runs.Boot)
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    for _, run in pairs(Runs.list) do
        Runs.Stop(run, 'resource_stop')
    end
    for src in pairs(Runs.bySrc) do
        local ped = GetPlayerPed(src)
        if ped and ped ~= 0 then SetPlayerRoutingBucket(src, 0) end
        if Progress then
            if Progress.SaveAsync then Progress.SaveAsync(src) else Progress.Save(src) end
        end
    end
    if Progress and Progress.SaveAllAsync then Progress.SaveAllAsync() end
    if PhoneApp then PhoneApp.Unregister() end
    GlobalState.baashaEvents = { state = 'idle', next = nil, running = {} }
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    for _, run in pairs(Runs.list) do
        Runs.CleanupEntities(run)
        if NPCs then NPCs.Clear(run) end
    end
end)
