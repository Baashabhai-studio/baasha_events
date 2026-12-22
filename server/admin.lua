-- FILE: server/admin.lua
-- Baasha Studio — baasha_events — the admin panel data, the player panel data and every request
-- the NUI can make. One net event answers all of them; the server checks every value.

Admin = {}

local DAY_KEYS = {
    [0] = 'panel.sunday', [1] = 'panel.monday', [2] = 'panel.tuesday', [3] = 'panel.wednesday',
    [4] = 'panel.thursday', [5] = 'panel.friday', [6] = 'panel.saturday',
}

local SETTING_RULES = {
    auto = 'bool',
    interval = { number = true, min = 5, max = 240 },
    notice = { number = true, min = 15, max = 600 },
    quietHours = 'bool',
    quietFrom = 'clock',
    quietTo = 'clock',
    noRepeat = { number = true, min = 0, max = 20 },
    minOnline = { number = true, min = 0, max = 200 },
    maxParallel = { number = true, min = 1, max = 10 },
    missionsEnabled = 'bool',
    moneyCap = { number = true, min = 0, max = 100000000 },
    itemsCap = { number = true, min = 0, max = 1000 },
    playtimeReward = { number = true, min = 0, max = 1000000 },
    playtimeEnabled = 'bool',
    streakEnabled = 'bool',
    levelRewards = 'bool',
    autoDifficulty = 'bool',
    discordAnnounce = 'bool',
    discordResults = 'bool',
}

---@param src number
---@return boolean
function Admin.IsAdmin(src)
    if not src or src <= 0 then return false end
    if Bridge.Permissions.HasAce(src, 'baasha_events.admin') then return true end
    return Bridge.Permissions.IsAdmin(src) == true
end

-- ════════════════════════════════════════════════════════════════════════════
-- SHARED SHAPES
-- ════════════════════════════════════════════════════════════════════════════

---@param def table
---@return table
local function defRow(def)
    local typeDef = EventTypes.Get(def.type)
    return {
        id = def.id,
        name = def.name,
        type = def.type,
        typeLabel = typeDef and L(typeDef.label) or def.type,
        difficulty = def.difficulty,
        icon = typeDef and typeDef.icon or 'fas fa-flag',
        enabled = def.enabled,
        points = type(def.points) == 'table' and #def.points or 0,
        settings = def.settings or {},
    }
end

---@param run table
---@return table
local function runRow(run)
    local players = {}
    for index = 1, #run.order do
        local src = run.order[index]
        local p = Runs.Player(run, src)
        if p then
            players[#players + 1] = {
                src = src,
                name = p.name,
                team = p.team,
                teamName = p.team and Teams.Name(p.team) or nil,
                place = Runs.RankOf(run, src) or 0,
                score = p.score or 0,
            }
        end
    end
    return {
        id = run.id,
        name = run.name,
        type = run.typeId,
        difficulty = run.difficulty,
        state = run.state,
        players = players,
        playerCount = #players,
        max = run.settings.maxPlayers,
        bucket = run.bucket,
        timeLeft = math.max(0, math.ceil(((tonumber(run.endsMs) or 0) - GetGameTimer()) / 1000)),
        startedAt = run.startedAt,
        test = run.test == true,
        teams = run.settings.teams == true,
        teamScores = run.teamScores,
    }
end

---@return table
local function typesPayload()
    local out = {}
    for index = 1, #EventTypes.order do
        local typeDef = EventTypes.defs[EventTypes.order[index]]
        local kinds = {}
        for kindIndex = 1, #typeDef.points do
            local kind = typeDef.points[kindIndex]
            local minCount, maxCount = EventTypes.LimitOf(typeDef.id, kind)
            local info = (Config.PointKinds or {})[kind] or {}
            kinds[#kinds + 1] = {
                kind = kind,
                label = L(tostring(info.label or ('point.' .. kind))),
                icon = info.icon,
                min = minCount,
                max = maxCount,
                area = EventTypes.IsArea(typeDef.id, kind),
            }
        end
        out[#out + 1] = {
            id = typeDef.id,
            label = L(typeDef.label),
            line = L('type.' .. typeDef.id .. '.line'),
            difficulty = typeDef.difficulty,
            icon = typeDef.icon,
            combat = typeDef.combat == true,
            kinds = kinds,
            defaults = EventTypes.Settings(typeDef.id),
        }
    end
    return out
end

-- ════════════════════════════════════════════════════════════════════════════
-- PLAYER PANEL
-- ════════════════════════════════════════════════════════════════════════════

---@return table
local function schedulePayload()
    local rows = DB.ScheduleAll()
    local days = {}
    for index = 0, 6 do days[index] = L(DAY_KEYS[index]) end
    local out = {}
    for index = 1, #rows do
        local booking = rows[index]
        local def = booking.def_id > 0 and DB.DefGet(booking.def_id) or nil
        out[#out + 1] = {
            id = booking.id,
            day = booking.day,
            dayLabel = days[booking.day] or tostring(booking.day),
            time = booking.time,
            defId = booking.def_id,
            name = def and def.name or '-',
            difficulty = def and def.difficulty or 'normal',
            enabled = booking.enabled,
        }
    end
    table.sort(out, function(a, b)
        if a.day ~= b.day then return a.day < b.day end
        return a.time < b.time
    end)
    return { bookings = out, days = days, interval = tonumber(Runs.Setting('interval')) or 30,
        auto = Runs.Setting('auto') == true, next = Scheduler.NextInfo() }
end

---@param src number
---@return table
local function nextPayload(src)
    local events = GlobalState.baashaEvents or {}
    local notice = nil
    local running = {}
    for _, run in pairs(Runs.list) do
        if run.state == 'running' then
            running[#running + 1] = {
                id = run.id, name = run.name, difficulty = run.difficulty,
                players = Runs.PlayerCount(run), max = run.settings.maxPlayers,
                timeLeft = math.max(0, math.ceil(((tonumber(run.endsMs) or 0) - GetGameTimer()) / 1000)),
            }
        elseif run.state == 'notice' and not run.test then
            if not notice then
                notice = {
                    id = run.id, name = run.name, difficulty = run.difficulty,
                    joined = Runs.PlayerCount(run), max = run.settings.maxPlayers,
                    startsAt = run.startsAt, teams = run.settings.teams == true,
                    seconds = math.max(0, (run.startsAt or os.time()) - os.time()),
                    joinable = Runs.JoinBlocked(run, src) == nil,
                }
            end
        end
    end
    return {
        next = Scheduler.NextInfo(),
        notice = notice,
        running = running,
        state = events.state,
        interval = tonumber(Runs.Setting('interval')) or 30,
        auto = Runs.Setting('auto') == true,
        myRun = Admin.RunsFor(src),
    }
end

--- The run a player is in, in the shape the panel uses.
---@param src number
---@return table|nil
function Admin.RunsFor(src)
    local run = Runs.GetRunOf(src)
    if not run then return nil end
    return {
        id = run.id, name = run.name, difficulty = run.difficulty,
        players = Runs.PlayerCount(run), max = run.settings.maxPlayers,
        timeLeft = math.max(0, math.ceil(((tonumber(run.endsMs) or 0) - GetGameTimer()) / 1000)),
    }
end

--- Leaderboards grouped per type, with the asking player's rank.
---@param src number
---@return table
local function leaderboardsPayload(src)
    local row = Progress.Get(src)
    local license = row and row.license or ''

    local function period(periodName)
        local rows = DB.ResultsBoard(periodName)
        local byType, order = {}, {}
        for index = 1, #rows do
            local entry = rows[index]
            local typeId = tostring(entry.type or '')
            if typeId ~= '' then
                if not byType[typeId] then
                    byType[typeId] = { type = typeId, label = L('type.' .. typeId .. '.label'), rows = {} }
                    order[#order + 1] = typeId
                end
                byType[typeId].rows[#byType[typeId].rows + 1] = {
                    name = tostring(entry.char_name or 'Unknown'),
                    license = tostring(entry.license or ''),
                    points = tonumber(entry.points) or 0,
                    entries = tonumber(entry.entries) or 0,
                }
            end
        end
        local out = {}
        for index = 1, #order do
            local group = byType[order[index]]
            table.sort(group.rows, function(a, b)
                if a.points ~= b.points then return a.points > b.points end
                return a.entries > b.entries
            end)
            local top, mine = {}, nil
            for rowIndex = 1, math.min(10, #group.rows) do
                local entry = group.rows[rowIndex]
                top[#top + 1] = {
                    rank = rowIndex, name = entry.name, points = entry.points, entries = entry.entries,
                    me = entry.license == license,
                }
            end
            for rowIndex = #group.rows, 1, -1 do
                if group.rows[rowIndex].license == license then
                    mine = { rank = rowIndex, name = group.rows[rowIndex].name,
                        points = group.rows[rowIndex].points }
                end
            end
            out[#out + 1] = { type = group.type, label = group.label, rows = top, me = mine }
        end
        return out
    end

    return {
        week = period('week'),
        season = period('season'),
        all = period('all'),
        seasonNumber = DB.Season().number,
        seasonEnds = DB.Season().endsAt,
        pointsLabel = L('panel.season_points'),
    }
end

---@return table
local function resultsPayload()
    local recent = DB.ResultsRecent(100)
    local out = {}
    for index = 1, #recent do
        local row = recent[index]
        out[#out + 1] = {
            runId = tostring(row.run_id or ''),
            type = tostring(row.type or ''),
            name = tostring(row.char_name or ''),
            place = tonumber(row.place) or 0,
            team = tostring(row.team or ''),
            timeMs = tonumber(row.time_ms) or 0,
            score = tonumber(row.score) or 0,
            xp = tonumber(row.xp) or 0,
            createdAt = tonumber(row.created_at) or 0,
            when = os.date('%d.%m %H:%M', tonumber(row.created_at) or os.time()),
        }
    end
    return { recent = out, weeklyTop = leaderboardsPayload(0).week, seasonTop = leaderboardsPayload(0).season }
end

---@return table
local function adminOverview(src)
    local defs = {}
    local all = DB.DefsAll()
    for index = 1, #all do defs[#defs + 1] = defRow(all[index]) end

    local running = {}
    for _, run in pairs(Runs.list) do running[#running + 1] = runRow(run) end
    table.sort(running, function(a, b) return tostring(a.id) < tostring(b.id) end)

    local season = DB.Season()
    local settings = {}
    for key, value in pairs(Config.SettingsDefaults or {}) do
        settings[key] = Runs.Setting(key)
    end
    settings.auto = Runs.Setting('auto') == true
    settings.quietHours = Runs.Setting('quietHours') == true

    local missions = {}
    for index = 1, #(Config.Missions or {}) do
        local mission = Config.Missions[index]
        missions[#missions + 1] = {
            id = mission.id,
            label = L('mission.' .. tostring(mission.id)),
            icon = mission.icon,
            goal = tonumber(mission.goal) or 1,
            metric = tostring(mission.metric or ''),
        }
    end

    return {
        defs = defs,
        types = typesPayload(),
        running = running,
        settings = settings,
        missions = missions,
        season = {
            number = season.number,
            startedAt = season.startedAt,
            endsAt = season.endsAt,
            startText = os.date('%d.%m.%Y', season.startedAt),
            endText = os.date('%d.%m.%Y', season.endsAt),
            daysLeft = math.max(0, math.floor(((tonumber(season.endsAt) or 0) - os.time()) / 86400)),
        },
        schedule = schedulePayload(),
        difficultyMix = Config.DifficultyMix or {},
        limits = {
            moneyCap = tonumber(Runs.Setting('moneyCap')) or Config.DailyCaps.money,
            itemsCap = tonumber(Runs.Setting('itemsCap')) or Config.DailyCaps.items,
            playtimeReward = tonumber(Runs.Setting('playtimeReward')) or 1000,
            maxParallel = tonumber(Runs.Setting('maxParallel')) or 2,
        },
        canEdit = Admin.IsAdmin(src),
    }
end

-- ════════════════════════════════════════════════════════════════════════════
-- DEFINITION SAVING
-- ════════════════════════════════════════════════════════════════════════════

--- Clean the settings an admin sends for a definition.
---@param typeId string
---@param settings table
---@return table
local function cleanSettings(typeId, settings)
    local defaults = EventTypes.Settings(typeId)
    local out = {}
    local source = type(settings) == 'table' and settings or {}
    for key, value in pairs(defaults) do out[key] = value end

    local function numberKey(key, min, max)
        local number = tonumber(source[key])
        if number then out[key] = math.floor(BE.Clamp(number, min, max)) end
    end

    numberKey('minPlayers', 1, 64)
    numberKey('maxPlayers', 1, 64)
    numberKey('timeLimit', 60, 7200)
    numberKey('laps', 1, 5)
    numberKey('minOnline', 0, 200)
    numberKey('teamSize', 0, 32)
    if out.minPlayers and out.maxPlayers and out.minPlayers > out.maxPlayers then
        out.minPlayers = out.maxPlayers
    end
    if source.teams ~= nil then out.teams = source.teams == true end
    if source.allowDutyServices ~= nil then out.allowDutyServices = source.allowDutyServices == true end

    if type(source.vehicle) == 'string' and source.vehicle ~= '' then
        out.vehicle = BE.Trim(source.vehicle, 32):lower()
    end
    if type(source.allowedJobs) == 'table' then
        local list = {}
        for index = 1, math.min(12, #source.allowedJobs) do
            local job = BE.Trim(source.allowedJobs[index], 32)
            if job ~= '' then list[#list + 1] = job end
        end
        out.allowedJobs = list
    end
    if type(source.blockedJobs) == 'table' then
        local list = {}
        for index = 1, math.min(12, #source.blockedJobs) do
            local job = BE.Trim(source.blockedJobs[index], 32)
            if job ~= '' then list[#list + 1] = job end
        end
        out.blockedJobs = list
    end
    return out
end

--- Save (insert or update) a definition.
---@param src number
---@param payload table
---@return table
local function saveDefinition(src, payload)
    local def = type(payload.def) == 'table' and payload.def or payload
    local typeId = BE.Trim(def.type, 32)
    local typeDef = EventTypes.Get(typeId)
    if not typeDef then return { ok = false, error = L('errors.unknown_type') } end

    local name = BE.Trim(def.name, 64)
    if name == '' then return { ok = false, error = L('errors.invalid_name') } end

    local difficulty = tostring(def.difficulty or typeDef.difficulty)
    if not Config.Difficulty[difficulty] then difficulty = typeDef.difficulty end

    local points = BE.CopyPoints(def.points)
    local ok, err = EventTypes.ValidatePoints(typeId, points)
    if not ok then
        return { ok = false, error = L('errors.invalid_def') .. ' (' .. tostring(err) .. ')' }
    end

    local settings = cleanSettings(typeId, def.settings)
    settings.difficulty = nil
    local id = tonumber(def.id) or 0
    local entry = {
        id = id,
        name = name,
        type = typeId,
        difficulty = difficulty,
        enabled = def.enabled ~= false,
        settings = settings,
        points = points,
        created_by = BE.Trim(Bridge.Framework.GetName(src), 64),
    }
    if id > 0 then
        DB.DefUpdate(entry)
    else
        id = DB.DefInsert(entry) or 0
        entry.id = id
    end
    Bridge.Logs.Log('events', L('admin.saved'), ('%s (%s)'):format(name, typeId), nil, 'green', src)
    return { ok = true, id = id, def = defRow(entry) }
end

-- ════════════════════════════════════════════════════════════════════════════
-- REQUEST ROUTER
-- ════════════════════════════════════════════════════════════════════════════

local function panelRoute(src, route)
    if route == 'panel:next' then return { ok = true, data = nextPayload(src) } end
    if route == 'panel:schedule' then return { ok = true, data = schedulePayload() } end
    if route == 'panel:profile' then return { ok = true, data = Progress.ProfileData(src) } end
    if route == 'panel:missions' then return { ok = true, data = Progress.MissionsData(src) } end
    if route == 'panel:leaderboards' then return { ok = true, data = leaderboardsPayload(src) } end
    if route == 'panel:rewards' then return { ok = true, data = Progress.RewardsData(src) } end
    if route == 'phone:data' then return { ok = true, data = PhoneApp.Data(src) } end
    return nil
end

local function adminRoute(src, route, payload)
    if route == 'admin:overview' then return { ok = true, data = adminOverview(src) } end
    if route == 'admin:results' then return { ok = true, data = resultsPayload() } end

    if route == 'admin:save' then
        return saveDefinition(src, payload or {})
    end

    if route == 'admin:delete' then
        local id = tonumber(payload and payload.id) or 0
        if id <= 0 then return { ok = false, error = L('errors.something_wrong') } end
        DB.DefDelete(id)
        Bridge.Logs.Log('events', L('admin.delete'), ('definition #%d'):format(id), nil, 'red', src)
        return { ok = true }
    end

    if route == 'admin:duplicate' then
        local def = DB.DefGet(tonumber(payload and payload.id) or 0)
        if not def then return { ok = false, error = L('errors.event_gone') } end
        def.id = 0
        def.name = BE.Trim(def.name .. ' copy', 64)
        def.created_by = BE.Trim(Bridge.Framework.GetName(src), 64)
        local id = DB.DefInsert(def)
        return { ok = true, id = id }
    end

    if route == 'admin:enable' then
        local def = DB.DefGet(tonumber(payload and payload.id) or 0)
        if not def then return { ok = false, error = L('errors.event_gone') } end
        def.enabled = payload.enabled == true
        DB.DefUpdate(def)
        return { ok = true }
    end

    if route == 'admin:start' or route == 'admin:test' then
        local def = DB.DefGet(tonumber(payload and payload.id) or 0)
        if not def then return { ok = false, error = L('errors.event_gone') } end
        local test = route == 'admin:test'
        local run, err = Scheduler.AdminStart(def, src, test)
        if not run then return { ok = false, error = L('admin.start_failed') .. ' (' .. tostring(err) .. ')' } end
        return { ok = true, runId = run.id }
    end

    if route == 'admin:stop' or route == 'admin:endpay' then
        local run = Runs.list[tostring(payload and payload.runId)]
        if not run then return { ok = false, error = L('errors.event_gone') } end
        if route == 'admin:stop' then
            Runs.Stop(run, 'admin')
        else
            Runs.Finish(run, 'admin')
        end
        return { ok = true }
    end

    if route == 'admin:kick' then
        local run = Runs.list[tostring(payload and payload.runId)]
        if not run then return { ok = false, error = L('errors.event_gone') } end
        local target = tonumber(payload and payload.src) or 0
        if not Runs.Player(run, target) then return { ok = false, error = L('errors.player_gone') } end
        Runs.RemovePlayer(run, target, 'kicked', {})
        return { ok = true }
    end

    if route == 'admin:settings' then
        local incoming = type(payload and payload.settings) == 'table' and payload.settings or {}
        local changed = 0
        for key, rule in pairs(SETTING_RULES) do
            local value = incoming[key]
            if value ~= nil then
                if rule == 'bool' then
                    DB.SettingsSet(key, value == true)
                    changed = changed + 1
                elseif rule == 'clock' then
                    local text = tostring(value or '')
                    if BE.ParseClock(text) then
                        DB.SettingsSet(key, text)
                        changed = changed + 1
                    end
                elseif type(rule) == 'table' then
                    local number = tonumber(value)
                    if number then
                        DB.SettingsSet(key, math.floor(BE.Clamp(number, rule.min, rule.max)))
                        changed = changed + 1
                    end
                end
            end
        end
        if changed > 0 then
            Scheduler.Refresh()
            Runs.PushState()
        end
        return { ok = true, changed = changed }
    end

    if route == 'admin:booking_add' then
        local day = tonumber(payload and payload.day) or 0
        local time = tostring(payload and payload.time or '')
        local defId = tonumber(payload and payload.defId) or 0
        if day < 0 or day > 6 or not BE.ParseClock(time) then
            return { ok = false, error = L('errors.something_wrong') }
        end
        if not DB.DefGet(defId) then return { ok = false, error = L('errors.event_gone') } end
        DB.ScheduleInsert({ day = day, time = time, def_id = defId, enabled = true })
        Scheduler.Refresh()
        return { ok = true }
    end

    if route == 'admin:booking_delete' then
        DB.ScheduleDelete(tonumber(payload and payload.id) or 0)
        Scheduler.Refresh()
        return { ok = true }
    end

    if route == 'admin:booking_toggle' then
        DB.ScheduleSetEnabled(tonumber(payload and payload.id) or 0, payload.enabled == true)
        Scheduler.Refresh()
        return { ok = true }
    end

    if route == 'admin:season_end' then
        Progress.EndSeason()
        return { ok = true }
    end

    return nil
end

--- Answer one NUI request.
---@param src number
---@param id number
---@param route string
---@param payload table
local function respond(src, id, route, payload)
    local response = nil
    local ok, value = pcall(function()
        local panel = panelRoute(src, route)
        if panel then return panel end
        if not Admin.IsAdmin(src) then
            return { ok = false, error = L('errors.not_admin') }
        end
        return adminRoute(src, route, payload)
    end)
    if not ok then
        print(('^1[baasha_events]^7 request "%s" failed: %s^7'):format(tostring(route), tostring(value)))
        response = { ok = false, error = L('errors.something_wrong') }
    else
        response = value or { ok = false, error = L('errors.something_wrong') }
    end
    if type(response) ~= 'table' then response = { ok = false } end
    response.id = id
    TriggerClientEvent('baasha_events:client:reply', src, id, route, response)
end

RegisterNetEvent('baasha_events:server:request', function(id, route, payload)
    local src = source
    if not src or src <= 0 then return end
    if type(route) ~= 'string' or #route > 40 then return end
    if not Bridge.Security.RateLimit(src, 'event_request', 40, 10000) then return end

    if route == 'join' then
        local runId = tostring(payload and payload.runId or '')
        local team = payload and payload.team
        if team ~= 'a' and team ~= 'b' then team = nil end
        local ok, err = Runs.Join(runId, src, team)
        TriggerClientEvent('baasha_events:client:reply', src, id, route,
            { ok = ok, id = id, error = ok and nil or L('errors.' .. tostring(err)) })
        return
    end
    if route == 'leave' then
        local ok, err = Runs.Leave(src)
        TriggerClientEvent('baasha_events:client:reply', src, id, route,
            { ok = ok, id = id, error = ok and nil or L('errors.' .. tostring(err)) })
        return
    end

    respond(src, id, route, type(payload) == 'table' and payload or {})
end)

--- Is this player allowed to open the admin panel?
---@param src number
---@return boolean
function Admin.CanOpen(src)
    return Admin.IsAdmin(src)
end
