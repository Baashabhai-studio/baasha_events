-- FILE: server/scheduler.lua
-- Baasha Studio — baasha_events — the automatic 30 minute event, the weekly calendar, quiet hours,
-- the difficulty mix and the "no repeat" rule.

Scheduler = {
    nextAt = nil,
    nextDef = nil,
    lastIds = {},
    firedBookings = {},
    started = false,
}

local MAX_RECENT = 12

--- Online player count.
---@return number
function Scheduler.OnlineCount()
    local players = Bridge.Framework.GetLoadedPlayers()
    if type(players) ~= 'table' then return 0 end
    return #players
end

--- true when the clock is inside the quiet hours.
---@return boolean
function Scheduler.InQuietHours()
    if Runs.Setting('quietHours') ~= true then return false end
    local from = BE.ParseClock(tostring(Runs.Setting('quietFrom') or '03:00')) or 180
    local to = BE.ParseClock(tostring(Runs.Setting('quietTo') or '09:00')) or 540
    local now = BE.ClockNow()
    if from == to then return false end
    if from < to then return now >= from and now < to end
    return now >= from or now < to
end

--- Remember the last started definitions (survives a restart through the settings table).
---@param defId number
function Scheduler.Remember(defId)
    local list = DB.SettingsGet('recentDefs', {})
    if type(list) ~= 'table' then list = {} end
    table.insert(list, 1, tonumber(defId) or 0)
    while #list > MAX_RECENT do table.remove(list) end
    DB.SettingsSet('recentDefs', list)
    Scheduler.lastIds = list
end

---@return table
function Scheduler.Recent()
    if #Scheduler.lastIds == 0 then
        local list = DB.SettingsGet('recentDefs', {})
        if type(list) == 'table' then Scheduler.lastIds = list end
    end
    return Scheduler.lastIds
end

--- The difficulties allowed by the online count.
---@param online number
---@return table
function Scheduler.AllowedDifficulties(online)
    local allowed = {}
    if Runs.Setting('autoDifficulty') == false then
        return { normal = true, hard = true, veryhard = true }
    end
    local mix = Config.DifficultyMix or {}
    for index = 1, #mix do
        local row = mix[index]
        if online >= (tonumber(row.minOnline) or 0) and online <= (tonumber(row.maxOnline) or 9999) then
            for difficulty, value in pairs(row.allowed or {}) do
                if value then allowed[difficulty] = true end
            end
        end
    end
    if BE.Count(allowed) == 0 then
        allowed = { normal = true, hard = true, veryhard = true }
    end
    return allowed
end

--- Pick a definition for the next automatic event, or nil.
---@return table|nil
function Scheduler.PickDef()
    local defs = DB.DefsAll()
    local online = Scheduler.OnlineCount()
    local minOnline = tonumber(Runs.Setting('minOnline')) or 2
    local allowed = Scheduler.AllowedDifficulties(online)
    local recent = Scheduler.Recent()
    local noRepeat = tonumber(Runs.Setting('noRepeat')) or 3

    local pool = {}
    for index = 1, #defs do
        local def = defs[index]
        local typeDef = EventTypes.Get(def.type)
        local typeSettings = typeDef and EventTypes.Settings(def.type) or {}
        local minPlayers = tonumber(typeSettings.minOnline) or minOnline
        local blocked = false

        for recentIndex = 1, math.min(noRepeat, #recent) do
            if tonumber(recent[recentIndex]) == def.id then blocked = true break end
        end
        if not blocked and def.enabled and typeDef and allowed[def.difficulty]
            and online >= math.max(minOnline, minPlayers) then
            pool[#pool + 1] = def
        end
    end

    if #pool == 0 then
        -- fall back to any enabled event of an allowed difficulty when "no repeat" emptied the pool
        for index = 1, #defs do
            local def = defs[index]
            if def.enabled and allowed[def.difficulty] and EventTypes.Get(def.type) then
                pool[#pool + 1] = def
            end
        end
    end
    if #pool == 0 then return nil end
    BE.Shuffle(pool)
    return pool[1]
end

--- Start a definition through the scheduler (auto event).
---@param def table
---@return table|nil
function Scheduler.Start(def)
    local run, err = Runs.Create(def, { admin = false, notice = tonumber(Runs.Setting('notice')) })
    if not run then
        BE.Debug('scheduler could not start ' .. tostring(def.name) .. ': ' .. tostring(err))
        return nil
    end
    Scheduler.Remember(def.id)
    return run
end

--- Plan the next automatic event.
function Scheduler.Refresh()
    Scheduler.bookingCache = nil
    local interval = math.max(5, tonumber(Runs.Setting('interval')) or 30)
    local def = Scheduler.PickDef()
    if not def then
        Scheduler.nextDef = nil
        Scheduler.nextAt = nil
        return
    end
    Scheduler.nextDef = def
    Scheduler.nextAt = os.time() + interval * 60
    BE.Debug(('next auto event "%s" in %d minutes'):format(tostring(def.name), interval))
end

--- Info for GlobalState and the UI.
---@return table|nil
function Scheduler.NextInfo()
    -- a booked event that comes first wins
    local booking = Scheduler.NextBooking()
    local autoAt = Scheduler.nextAt
    if booking and (not autoAt or booking.startsAt < autoAt) then
        return { label = booking.label, difficulty = booking.difficulty, startsAt = booking.startsAt }
    end
    if autoAt and Scheduler.nextDef then
        return {
            label = tostring(Scheduler.nextDef.name or 'Event'),
            difficulty = tostring(Scheduler.nextDef.difficulty or 'normal'),
            startsAt = autoAt,
        }
    end
    return nil
end

--- The weekly bookings, cached for 15 seconds (the panel joins can be frequent).
---@return table
function Scheduler.Bookings()
    local now = GetGameTimer()
    if Scheduler.bookingCache and (now - (tonumber(Scheduler.bookingAt) or 0)) < 15000 then
        return Scheduler.bookingCache
    end
    Scheduler.bookingCache = DB.ScheduleAll()
    Scheduler.bookingAt = now
    return Scheduler.bookingCache
end

--- The next booking of the week (as a timestamp).
---@return table|nil
function Scheduler.NextBooking()
    local rows = Scheduler.Bookings()
    if #rows == 0 then return nil end
    local now = os.date('*t')
    local today = (tonumber(now.wday) or 1) - 1      -- 0 = Sunday
    local minutesNow = BE.ClockNow()
    local best = nil
    for index = 1, #rows do
        local booking = rows[index]
        if booking.enabled then
            local target = BE.ParseClock(booking.time)
            local def = booking.def_id > 0 and DB.DefGet(booking.def_id) or nil
            if target and def then
                local offset = (tonumber(booking.day) or 0) - today
                if offset < 0 then offset = offset + 7 end
                local startsAt = BE.DayStart() + offset * 86400 + target * 60
                if offset == 0 and target <= minutesNow then
                    startsAt = startsAt + 7 * 86400
                end
                if not best or startsAt < best.startsAt then
                    best = {
                        startsAt = startsAt,
                        label = tostring(def.name),
                        difficulty = tostring(def.difficulty or 'normal'),
                        id = booking.id,
                        defId = def.id,
                    }
                end
            end
        end
    end
    return best
end

--- Fire any booking that is due right now.
function Scheduler.CheckBookings()
    local rows = Scheduler.Bookings()
    if #rows == 0 then return end
    local now = os.date('*t')
    local today = (tonumber(now.wday) or 1) - 1
    local stamp = os.date('%Y-%m-%d %H:%M')
    for index = 1, #rows do
        local booking = rows[index]
        if booking.enabled and (tonumber(booking.day) or 0) == today and booking.time == os.date('%H:%M') then
            local key = ('%d|%s'):format(booking.id, stamp)
            if not Scheduler.firedBookings[key] then
                Scheduler.firedBookings[key] = true
                local def = booking.def_id > 0 and DB.DefGet(booking.def_id) or nil
                if def and def.enabled and EventTypes.Get(def.type) then
                    local run = Runs.Create(def, { admin = false, notice = tonumber(Runs.Setting('notice')) })
                    if run then
                        Scheduler.Remember(def.id)
                        Scheduler.Refresh()
                    end
                end
            end
        end
    end
    -- forget old keys now and then
    local keys = 0
    for _ in pairs(Scheduler.firedBookings) do keys = keys + 1 end
    if keys > 200 then Scheduler.firedBookings = {} end
end

--- Start a definition right now because an admin asked (30 second join window).
---@param def table
---@param src number|nil
---@param test boolean|nil
---@return table|nil, string|nil
function Scheduler.AdminStart(def, src, test)
    if test then
        return Runs.Create(def, { admin = true, test = true, src = src, notice = 0 })
    end
    local run, err = Runs.Create(def, { admin = true, src = src, notice = 30 })
    if run then Scheduler.Remember(def.id) end
    return run, err
end

function Scheduler.Boot()
    if Scheduler.started then return end
    Scheduler.started = true
    Scheduler.lastIds = DB.SettingsGet('recentDefs', {}) or {}
    Scheduler.Refresh()
    Runs.PushState()

    CreateThread(function()
        local nextBookingCheck = 0
        while true do
            Wait(15000)
            local now = os.time()

            if now >= nextBookingCheck then
                nextBookingCheck = now + 15
                pcall(Scheduler.CheckBookings)
            end

            if Runs.Setting('auto') == false then
                Scheduler.nextAt = nil
                Runs.PushState()
            elseif not Scheduler.InQuietHours() then
                if not Scheduler.nextAt then
                    Scheduler.Refresh()
                    Runs.PushState()
                elseif now >= Scheduler.nextAt then
                    if Runs.ActiveCount() >= tonumber(Runs.Setting('maxParallel')) then
                        -- a run is already going: try again in two minutes
                        Scheduler.nextAt = now + 120
                        Runs.PushState()
                    elseif Scheduler.OnlineCount() < (tonumber(Runs.Setting('minOnline')) or 2) then
                        Scheduler.nextAt = now + 300
                        Runs.PushState()
                    else
                        local def = Scheduler.PickDef()
                        if not def then
                            Scheduler.nextAt = now + 600
                        else
                            Scheduler.Start(def)
                            Scheduler.Refresh()
                        end
                        Runs.PushState()
                    end
                end
            else
                Scheduler.nextAt = nil
            end
        end
    end)
end
