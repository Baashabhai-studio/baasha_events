-- FILE: server/progress.lua
-- Baasha Studio — baasha_events — XP, levels, daily missions, streaks, badges, seasons and stats.
-- Player progress lives in memory while online and is written every 2 minutes, on drop and on stop.

Progress = {
    online = {},
    saving = false,
}

local RACE_TYPES = {
    car_race = true, offroad_race = true, boat_race = true, air_race = true,
    cycle_race = true, marathon = true,
}

-- ════════════════════════════════════════════════════════════════════════════
-- LEVEL CURVE
-- ════════════════════════════════════════════════════════════════════════════

--- XP needed to go from `level` to `level + 1`.
---@param level number
---@return number
function Progress.XPForLevel(level)
    local base = tonumber(Config.Level.base) or 100
    local exponent = tonumber(Config.Level.exponent) or 1.5
    return math.max(1, math.floor(base * (math.max(1, level) ^ exponent) + 0.5))
end

--- Total XP needed to reach `level`.
---@param level number
---@return number
function Progress.TotalXP(level)
    local total = 0
    for index = 1, math.max(0, math.floor(level) - 1) do
        total = total + Progress.XPForLevel(index)
    end
    return total
end

--- level, xp inside the level, xp needed for the next level.
---@param xp number
---@return number, number, number
function Progress.LevelInfo(xp)
    local remaining = math.max(0, math.floor(tonumber(xp) or 0))
    local level = 1
    local maxLevel = tonumber(Config.Level.maxLevel) or 100
    while level < maxLevel do
        local needed = Progress.XPForLevel(level)
        if remaining < needed then
            return level, remaining, needed
        end
        remaining = remaining - needed
        level = level + 1
    end
    return maxLevel, 0, 0
end

---@param xp number
---@return number
function Progress.LevelFromXP(xp)
    return Progress.LevelInfo(xp)
end

-- ════════════════════════════════════════════════════════════════════════════
-- PLAYER ROWS
-- ════════════════════════════════════════════════════════════════════════════

---@param src number
---@return string|nil
function Progress.License(src)
    local data = Bridge.Framework.GetPlayerData(src)
    local license = type(data) == 'table' and tostring(data.license or data.identifier or '') or ''
    if license == '' then license = tostring(Bridge.Framework.GetLicense(src) or '') end
    if license == '' then return nil end
    return license
end

---@param src number
---@return table|nil
function Progress.Get(src)
    local row = Progress.online[src]
    if row then return row end
    return nil
end

--- Load a player (called on join and on resource start for everybody).
---@param src number
function Progress.Loaded(src)
    local license = Progress.License(src)
    if not license then return end
    local row = DB.PlayerLoad(license)
    if not row then row = {} end
    row.license = license
    row.char_name = tostring(Bridge.Framework.GetName(src) or row.char_name or 'Unknown')
    row.xp = tonumber(row.xp) or 0
    row.level = tonumber(row.level) or 1
    row.season_points = tonumber(row.season_points) or 0
    row.season = tonumber(row.season) or 1
    row.streak_days = tonumber(row.streak_days) or 0
    row.streak_last = tostring(row.streak_last or '')
    row.badges = type(row.badges) == 'table' and row.badges or {}
    row.title = tostring(row.title or '')
    row.joined = tonumber(row.joined) or 0
    row.wins = tonumber(row.wins) or 0
    row.best = type(row.best) == 'table' and row.best or {}
    row.best.diffs = type(row.best.diffs) == 'table' and row.best.diffs or {}
    row.src = src
    row.daily = nil
    row.dailyDay = nil

    local season = DB.Season()
    if row.season ~= (tonumber(season.number) or 1) then
        row.season = tonumber(season.number) or 1
        row.season_points = 0
    end

    -- a missed day ends the streak
    local today = BE.Day()
    if row.streak_last ~= '' and row.streak_last ~= today and row.streak_last ~= BE.Day(-1) then
        if row.streak_days > 0 then
            row.streak_days = 0
            Runs.Notify(src, L('streak.lost'), 'info')
        end
    end

    Progress.online[src] = row
    Progress.DailyRow(src)
    Progress.CheckBadges(src)
end

--- Save one player.
---@param src number
function Progress.Save(src)
    local row = Progress.online[src]
    if not row then return end
    DB.PlayerSave(row)
    if row.daily and row.dailyDay then
        DB.DailySave(row.license, row.dailyDay, row.daily)
    end
end

---@param src number
function Progress.Unload(src)
    Progress.Save(src)
    Progress.online[src] = nil
end

--- Save one player without yielding (used on resource stop).
---@param src number
function Progress.SaveAsync(src)
    local row = Progress.online[src]
    if not row then return end
    DB.PlayerSaveAsync(row)
    if row.daily and row.dailyDay then
        DB.DailySaveAsync(row.license, row.dailyDay, row.daily)
    end
end

function Progress.SaveAllAsync()
    for src in pairs(Progress.online) do
        local ok, err = pcall(Progress.SaveAsync, src)
        if not ok then BE.Debug('async save failed: ' .. tostring(err)) end
    end
end

--- Save every loaded player (a thread calls this every 2 minutes).
function Progress.SaveAll()
    if Progress.saving then return end
    Progress.saving = true
    for src in pairs(Progress.online) do
        local ok, err = pcall(Progress.Save, src)
        if not ok then BE.Debug('save failed: ' .. tostring(err)) end
    end
    Progress.saving = false
end

-- ════════════════════════════════════════════════════════════════════════════
-- DAILY ROW AND MISSIONS
-- ════════════════════════════════════════════════════════════════════════════

local function newMissions()
    local pool = {}
    local missions = Config.Missions or {}
    for index = 1, #missions do pool[index] = missions[index] end
    BE.Shuffle(pool)
    local out = {}
    local wanted = math.max(0, math.min(#pool, tonumber(Config.MissionsPerDay) or 3))
    for index = 1, wanted do
        out[pool[index].id] = { progress = 0, done = false }
    end
    return out
end

--- The daily row of a player (money, items, playtime, missions). Resets at midnight.
---@param src number
---@return table|nil
function Progress.DailyRow(src)
    local row = Progress.online[src]
    if not row then return nil end
    local today = BE.Day()
    if row.daily and row.dailyDay == today then return row.daily end

    if row.daily and row.dailyDay then
        DB.DailySave(row.license, row.dailyDay, row.daily)
    end

    local daily = DB.DailyLoad(row.license, today)
    daily.missions = type(daily.missions) == 'table' and daily.missions or {}
    if not Config.MissionsEnabled or not Runs.Setting('missionsEnabled') then
        daily.missions = {}
    elseif BE.Count(daily.missions) == 0 then
        daily.missions = newMissions()
        Runs.Notify(src, L('mission.new'), 'info')
        if PhoneApp then PhoneApp.Notify(src, { title = L('phone.missions'), text = L('mission.new') }) end
    end
    row.daily = daily
    row.dailyDay = today
    return daily
end

---@param src number
---@param amount number
function Progress.AddDailyMoney(src, amount)
    local daily = Progress.DailyRow(src)
    if not daily then return end
    daily.money = (tonumber(daily.money) or 0) + (tonumber(amount) or 0)
end

---@param src number
---@param amount number
function Progress.AddDailyItem(src, amount)
    local daily = Progress.DailyRow(src)
    if not daily then return end
    daily.items = (tonumber(daily.items) or 0) + (tonumber(amount) or 0)
end

--- Add a mission counter and complete missions that reach their goal.
---@param src number
---@param metric string
---@param amount number|nil
function Progress.AddMetric(src, metric, amount)
    local row = Progress.online[src]
    if not row or not metric then return end
    local daily = Progress.DailyRow(src)
    if not daily then return end
    local added = tonumber(amount) or 1
    for _, mission in ipairs(Config.Missions or {}) do
        if mission.metric == metric then
            local entry = daily.missions[mission.id]
            if type(entry) == 'table' and not entry.done then
                entry.progress = math.min(tonumber(mission.goal) or 1, (tonumber(entry.progress) or 0) + added)
                if entry.progress >= (tonumber(mission.goal) or 1) then
                    entry.done = true
                    Progress.CompleteMission(src, mission)
                end
            end
        end
    end
end

---@param src number
---@param mission table
function Progress.CompleteMission(src, mission)
    local row = Progress.online[src]
    if not row then return end
    local label = L('mission.' .. tostring(mission.id))
    Runs.Notify(src, L('mission.complete', { name = label }), 'success')
    if PhoneApp then
        PhoneApp.Notify(src, { title = L('phone.missions'), text = L('phone.mission_done', { name = label }) })
    end
    if mission.reward then
        Rewards.Give(src, mission.reward, 'mission_reward', false)
    end
    if (tonumber(mission.xp) or 0) > 0 then
        Progress.AddXP(src, tonumber(mission.xp) or 0, 'mission_reward')
    end
    Bridge.Logs.Log('events', L('log.reward'), ('Mission "%s" completed'):format(label), nil, 'green', src)
end

-- ════════════════════════════════════════════════════════════════════════════
-- XP AND LEVELS
-- ════════════════════════════════════════════════════════════════════════════

--- Add XP, level up, pay level rewards and check badges.
---@param src number
---@param amount number
---@param reason string|nil
---@return number xp, number level, number newLevel
function Progress.AddXP(src, amount, reason)
    local row = Progress.online[src]
    local gained = math.floor(tonumber(amount) or 0)
    if not row or gained == 0 then return row and row.xp or 0, row and row.level or 1, row and row.level or 1 end

    local oldLevel = Progress.LevelInfo(row.xp)
    row.xp = math.max(0, (tonumber(row.xp) or 0) + gained)
    local season = DB.Season()
    if row.season == (tonumber(season.number) or 1) then
        row.season_points = (tonumber(row.season_points) or 0) + gained
    end

    local level = Progress.LevelInfo(row.xp)
    row.level = level
    if level > oldLevel then
        Runs.Notify(src, L('levelup.text', { level = level }), 'success')
        if PhoneApp then
            PhoneApp.Notify(src, { title = L('levelup.title'), text = L('phone.level_up', { level = level }) })
        end
        local reward = (Config.LevelRewards or {})[level]
        if reward and Runs.Setting('levelRewards') then
            Rewards.Give(src, reward, 'level_reward', false)
        end
        Progress.CheckBadges(src)
        Bridge.Logs.Log('events', L('levelup.title'), ('%s reached level %d'):format(row.char_name, level),
            nil, 'green', src)
    end
    BE.Debug(('xp %+d for %s (%s), now %d'):format(gained, tostring(src), tostring(reason), row.xp))
    return row.xp, oldLevel, level
end

-- ════════════════════════════════════════════════════════════════════════════
-- STREAKS
-- ════════════════════════════════════════════════════════════════════════════

--- One active minute for a player. Called by the playtime loop.
---@param src number
function Progress.AddActiveMinute(src)
    local row = Progress.online[src]
    if not row then return end
    local daily = Progress.DailyRow(src)
    if not daily then return end
    daily.playtime_min = (tonumber(daily.playtime_min) or 0) + 1

    Progress.AddMetric(src, 'active_minutes', 1)

    local needed = tonumber(Config.Streak.activeMinutesPerDay) or 20
    if (tonumber(daily.playtime_min) or 0) < needed then return end
    local today = BE.Day()
    if row.streak_last == today then return end

    if row.streak_last == BE.Day(-1) then
        row.streak_days = (tonumber(row.streak_days) or 0) + 1
    else
        row.streak_days = 1
    end
    row.streak_last = today

    local reward = (Config.Streak.rewards or {})[row.streak_days]
    if reward and Runs.Setting('streakEnabled') then
        Runs.Notify(src, L('streak.text', { count = row.streak_days }), 'success')
        Rewards.Give(src, reward, 'streak_reward', false)
    end
    Progress.CheckBadges(src)
end

-- ════════════════════════════════════════════════════════════════════════════
-- BADGES
-- ════════════════════════════════════════════════════════════════════════════

---@param row table
---@param badge table
---@return boolean
local function badgeEarned(row, badge)
    local rule = tostring(badge.rule or '')
    local value = tonumber(badge.value) or 0
    if rule == 'wins' then return (tonumber(row.wins) or 0) >= value end
    if rule == 'events' then return (tonumber(row.joined) or 0) >= value end
    if rule == 'level' then return (tonumber(row.level) or 1) >= value end
    if rule == 'streak' then return (tonumber(row.streak_days) or 0) >= value end
    if rule == 'all_difficulties' then
        local diffs = type(row.best) == 'table' and type(row.best.diffs) == 'table' and row.best.diffs or {}
        return diffs.normal == true and diffs.hard == true and diffs.veryhard == true
    end
    if rule == 'season_top3' then return row.seasonTop3 == true end
    return false
end

--- Unlock every badge a player has earned.
---@param src number
function Progress.CheckBadges(src)
    local row = Progress.online[src]
    if not row then return end
    for index = 1, #(Config.Badges or {}) do
        local badge = Config.Badges[index]
        if not row.badges[badge.id] and badgeEarned(row, badge) then
            row.badges[badge.id] = true
            Runs.Notify(src, L('panel.badges') .. ': ' .. L('badge.' .. badge.id), 'success')
            Bridge.Logs.Log('events', L('panel.badges'), ('%s unlocked "%s"'):format(row.char_name, badge.id),
                nil, 'green', src)
        end
    end
end

-- ════════════════════════════════════════════════════════════════════════════
-- RUN HOOKS
-- ════════════════════════════════════════════════════════════════════════════

---@param src number
function Progress.Joined(src)
    local row = Progress.online[src]
    if not row then return end
    row.joined = (tonumber(row.joined) or 0) + 1
    Progress.AddMetric(src, 'events_joined', 1)
    Progress.AddXP(src, math.floor(Config.XP.join or 15), 'event_join')
end

--- Everything a finished run adds to the players' stats.
---@param run table
---@param results table
function Progress.RunFinished(run, results)
    for index = 1, #results do
        local row = results[index]
        local src = row.src
        local player = Progress.online[src]
        if player then
            if row.place == 1 and row.finished ~= false then
                player.wins = (tonumber(player.wins) or 0) + 1
                player.best.diffs = type(player.best.diffs) == 'table' and player.best.diffs or {}
                player.best.diffs[run.difficulty] = true
                Progress.AddMetric(src, 'wins', 1)
            end
            if row.finished ~= false then
                Progress.AddMetric(src, 'events_finished', 1)
                if RACE_TYPES[run.typeId] and row.place ~= 0 then
                    Progress.AddMetric(src, 'races_finished', 1)
                end
            end
            if (tonumber(row.timeMs) or 0) > 0 then
                player.best = type(player.best) == 'table' and player.best or {}
                local current = tonumber(player.best[run.typeId]) or 0
                if current == 0 or row.timeMs < current then
                    player.best[run.typeId] = row.timeMs
                end
            end
            Progress.CheckBadges(src)
        end
    end
    -- the run can have dropped players in the standings; their rows are saved on leave
    Progress.SaveAll()
end

-- ════════════════════════════════════════════════════════════════════════════
-- SEASON
-- ════════════════════════════════════════════════════════════════════════════

--- Rank of one player this season.
---@param src number
---@return number
function Progress.SeasonRank(src)
    local row = Progress.online[src]
    if not row then return 0 end
    local season = DB.Season()
    local ahead = DB.Scalar('SELECT COUNT(*) AS total FROM `baasha_events_players` WHERE `season` = ? AND `season_points` > ?',
        { tonumber(season.number) or 1, tonumber(row.season_points) or 0 })
    return (tonumber(ahead) or 0) + 1
end

--- End the season: pay the top 3, reset the season points, start the next season.
---@return boolean
function Progress.EndSeason()
    local season = DB.Season()
    local number = tonumber(season.number) or 1
    local top = DB.PlayersTopSeason(number)

    local winners = {}
    for index = 1, #top do
        local row = top[index]
        local reward = (Config.Season.rewards or {})[index]
        local title = ('%s #%d'):format(L('common.season'), index)
        winners[#winners + 1] = { name = tostring(row.char_name or 'Unknown'), points = tonumber(row.season_points) or 0 }

        local src = nil
        for playerSrc, player in pairs(Progress.online) do
            if player.license == tostring(row.license) then src = playerSrc break end
        end
        if src then
            local player = Progress.online[src]
            player.title = title
            player.seasonTop3 = true
            player.badges.season_top3 = true
            Progress.Save(src)
            Runs.Notify(src, L('season.winner', { number = number, name = player.char_name }), 'success')
            if PhoneApp then
                PhoneApp.Notify(src, { title = L('phone.season_end'), text = L('season.winner', {
                    number = number, name = player.char_name,
                }) })
            end
        else
            -- the winner is offline: keep the title and the badge for the next login
            local stored = DB.PlayerLoad(tostring(row.license))
            if stored then
                stored.title = title
                stored.badges = type(stored.badges) == 'table' and stored.badges or {}
                stored.badges.season_top3 = true
                DB.PlayerSave(stored)
            end
        end
        if reward and src then
            Rewards.Give(src, reward, 'season_reward', false)
        end
        Bridge.Logs.Log('events', L('season.title'), ('#%d %s - %d'):format(index, tostring(row.char_name),
            tonumber(row.season_points) or 0), nil, 'yellow', src)
    end

    local nextNumber = number + 1
    local now = os.time()
    DB.SetSeason({
        number = nextNumber,
        startedAt = now,
        endsAt = now + ((Config.Season.days or 30) * 86400),
    })

    for _, player in pairs(Progress.online) do
        player.season = nextNumber
        player.season_points = 0
    end
    Progress.SaveAll()

    local lines = {}
    for index = 1, #winners do
        lines[#lines + 1] = L('season.rank', {
            rank = index, name = winners[index].name, points = BE.Comma(winners[index].points),
        })
    end
    if #lines > 0 then
        Runs.Broadcast(L('season.title', { number = number }) .. ': ' .. table.concat(lines, ' | '), 'info')
    end
    Runs.Broadcast(L('season.started', { number = nextNumber }), 'success')
    if Discord then Discord.SeasonWinners(number, winners) end
    Runs.PushState()
    return true
end

--- A thread calls this: end the season when its date has passed.
function Progress.SeasonTick()
    local season = DB.Season()
    if os.time() < (tonumber(season.endsAt) or 0) then return end
    Progress.EndSeason()
end

-- ════════════════════════════════════════════════════════════════════════════
-- PANEL DATA
-- ════════════════════════════════════════════════════════════════════════════

local function rewardText(list)
    local parts = {}
    if type(list) == 'table' then
        for index = 1, #list do
            local entry = list[index]
            if entry.type == 'money' then
                parts[#parts + 1] = L('reward.money', {
                    currency = Config.Currency or '$', amount = BE.Comma(entry.amount or 0),
                })
            elseif entry.type == 'item' then
                parts[#parts + 1] = L('reward.item', { count = entry.count or 1, item = entry.name or 'item' })
            elseif entry.type == 'xp' then
                parts[#parts + 1] = L('reward.xp', { amount = entry.amount or 0 })
            end
        end
    end
    return #parts > 0 and table.concat(parts, ' + ') or L('reward.none')
end

--- The profile tab.
---@param src number
---@return table
function Progress.ProfileData(src)
    local row = Progress.Get(src)
    if not row then return {} end
    local level, current, needed = Progress.LevelInfo(row.xp)
    local badges = {}
    for index = 1, #(Config.Badges or {}) do
        local badge = Config.Badges[index]
        badges[#badges + 1] = {
            id = badge.id,
            label = L('badge.' .. badge.id),
            desc = L('badge.' .. badge.id .. '_desc'),
            icon = badge.icon,
            unlocked = row.badges[badge.id] == true,
        }
    end
    local best = {}
    local mine = DB.ResultsMine(row.license)
    for index = 1, #mine do
        local entry = mine[index]
        if (tonumber(entry.best) or 0) > 0 then
            best[#best + 1] = {
                type = tostring(entry.type),
                label = L('type.' .. tostring(entry.type) .. '.label'),
                best = BE.FormatTime((tonumber(entry.best) or 0) / 1000.0),
                entries = tonumber(entry.entries) or 0,
            }
        end
    end
    return {
        name = row.char_name,
        level = level,
        xp = row.xp,
        levelXp = current,
        levelNext = needed,
        seasonPoints = row.season_points,
        seasonRank = Progress.SeasonRank(src),
        streak = row.streak_days,
        title = row.title,
        joined = row.joined,
        wins = row.wins,
        badges = badges,
        best = best,
        season = DB.Season().number,
    }
end

--- The missions tab.
---@param src number
---@return table
function Progress.MissionsData(src)
    local row = Progress.Get(src)
    local daily = Progress.DailyRow(src)
    if not row or not daily then return { missions = {}, resetIn = 0 } end
    local out = {}
    for index = 1, #(Config.Missions or {}) do
        local mission = Config.Missions[index]
        local entry = daily.missions[mission.id]
        if type(entry) == 'table' then
            out[#out + 1] = {
                id = mission.id,
                label = L('mission.' .. mission.id),
                desc = L('mission.' .. mission.id .. '_desc'),
                icon = mission.icon,
                goal = tonumber(mission.goal) or 1,
                progress = tonumber(entry.progress) or 0,
                done = entry.done == true,
                reward = rewardText(mission.reward),
                xp = tonumber(mission.xp) or 0,
            }
        end
    end
    local resetIn = math.max(0, (BE.DayStart() + 86400) - os.time())
    return { missions = out, resetIn = resetIn, enabled = Config.MissionsEnabled and Runs.Setting('missionsEnabled') }
end

--- The rewards tab.
---@param src number
---@return table
function Progress.RewardsData(src)
    local daily = Progress.DailyRow(src)
    if not daily then return {} end
    local moneyCap = tonumber(Runs.Setting('moneyCap')) or Config.DailyCaps.money
    local itemsCap = tonumber(Runs.Setting('itemsCap')) or Config.DailyCaps.items
    local interval = tonumber(Config.Playtime.rewardEveryMinutes) or 60
    local paid = tonumber(daily.playtime_paid) or 0
    local minutes = tonumber(daily.playtime_min) or 0
    local maxPerDay = tonumber(Config.Playtime.maxPerDay) or 8
    local nextIn = 0
    if paid < maxPerDay then
        nextIn = math.max(0, ((paid + 1) * interval) - minutes)
    end
    return {
        money = tonumber(daily.money) or 0,
        moneyCap = moneyCap,
        items = tonumber(daily.items) or 0,
        itemsCap = itemsCap,
        minutes = minutes,
        nextPlaytime = nextIn,
        paid = paid,
        maxPerDay = maxPerDay,
        playtimeReward = rewardText({ { type = 'money', account = 'bank',
            amount = tonumber(Runs.Setting('playtimeReward')) or 1000 } }),
    }
end

--- The next event (for the phone and the next tab).
---@return table|nil
function Progress.NextEventData()
    if Scheduler and type(Scheduler.NextInfo) == 'function' then
        local nextInfo = Scheduler.NextInfo()
        if nextInfo then
            return {
                name = nextInfo.label,
                difficulty = nextInfo.difficulty,
                startsAt = nextInfo.startsAt,
                inSeconds = math.max(0, (tonumber(nextInfo.startsAt) or os.time()) - os.time()),
            }
        end
    end
    return nil
end

-- ════════════════════════════════════════════════════════════════════════════
-- BOOT
-- ════════════════════════════════════════════════════════════════════════════

function Progress.Boot()
    -- players already online when the resource restarts
    local loaded = Bridge.Framework.GetLoadedPlayers()
    if type(loaded) == 'table' then
        for index = 1, #loaded do
            local src = loaded[index]
            if type(src) == 'number' then Progress.Loaded(src) end
        end
    end
    Progress.SeasonTick()

    CreateThread(function()
        local nextSave = GetGameTimer() + 120000
        local nextSeason = GetGameTimer() + 300000
        while true do
            Wait(5000)
            if GetGameTimer() >= nextSave then
                nextSave = GetGameTimer() + 120000
                Progress.SaveAll()
            end
            if GetGameTimer() >= nextSeason then
                nextSeason = GetGameTimer() + 300000
                Progress.SeasonTick()
            end
        end
    end)
end
