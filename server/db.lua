-- FILE: server/db.lua
-- Baasha Studio — baasha_events — every database call in one place (oxmysql, `?` parameters only).

DB = {
    ready = false,
    settings = {},
    error = nil,
}

local TABLES = {
    [[CREATE TABLE IF NOT EXISTS `baasha_events_defs` (
        `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
        `name` VARCHAR(64) NOT NULL DEFAULT '',
        `type` VARCHAR(32) NOT NULL DEFAULT '',
        `difficulty` VARCHAR(16) NOT NULL DEFAULT 'normal',
        `enabled` TINYINT(1) NOT NULL DEFAULT 1,
        `settings` LONGTEXT NULL,
        `points` LONGTEXT NULL,
        `created_by` VARCHAR(64) NOT NULL DEFAULT '',
        `updated_at` INT UNSIGNED NOT NULL DEFAULT 0,
        PRIMARY KEY (`id`),
        KEY `type` (`type`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],

    [[CREATE TABLE IF NOT EXISTS `baasha_events_schedule` (
        `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
        `day` TINYINT UNSIGNED NOT NULL DEFAULT 0,
        `time` VARCHAR(5) NOT NULL DEFAULT '20:00',
        `def_id` INT UNSIGNED NOT NULL DEFAULT 0,
        `enabled` TINYINT(1) NOT NULL DEFAULT 1,
        PRIMARY KEY (`id`),
        KEY `day` (`day`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],

    [[CREATE TABLE IF NOT EXISTS `baasha_events_results` (
        `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
        `run_id` VARCHAR(48) NOT NULL DEFAULT '',
        `def_id` INT UNSIGNED NOT NULL DEFAULT 0,
        `type` VARCHAR(32) NOT NULL DEFAULT '',
        `license` VARCHAR(64) NOT NULL DEFAULT '',
        `char_name` VARCHAR(96) NOT NULL DEFAULT '',
        `place` INT NOT NULL DEFAULT 0,
        `team` VARCHAR(16) NOT NULL DEFAULT '',
        `time_ms` INT NOT NULL DEFAULT 0,
        `score` INT NOT NULL DEFAULT 0,
        `reward` LONGTEXT NULL,
        `xp` INT NOT NULL DEFAULT 0,
        `season` INT NOT NULL DEFAULT 0,
        `created_at` INT UNSIGNED NOT NULL DEFAULT 0,
        PRIMARY KEY (`id`),
        KEY `license` (`license`),
        KEY `type_created` (`type`, `created_at`),
        KEY `season` (`season`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],

    [[CREATE TABLE IF NOT EXISTS `baasha_events_players` (
        `license` VARCHAR(64) NOT NULL,
        `char_name` VARCHAR(96) NOT NULL DEFAULT '',
        `xp` INT NOT NULL DEFAULT 0,
        `level` INT NOT NULL DEFAULT 1,
        `season_points` INT NOT NULL DEFAULT 0,
        `season` INT NOT NULL DEFAULT 1,
        `streak_days` INT NOT NULL DEFAULT 0,
        `streak_last` DATE NULL,
        `badges` LONGTEXT NULL,
        `title` VARCHAR(48) NOT NULL DEFAULT '',
        `joined` INT NOT NULL DEFAULT 0,
        `wins` INT NOT NULL DEFAULT 0,
        `best` LONGTEXT NULL,
        `updated_at` INT UNSIGNED NOT NULL DEFAULT 0,
        PRIMARY KEY (`license`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],

    [[CREATE TABLE IF NOT EXISTS `baasha_events_daily` (
        `license` VARCHAR(64) NOT NULL,
        `day` DATE NOT NULL,
        `money` INT NOT NULL DEFAULT 0,
        `items` INT NOT NULL DEFAULT 0,
        `playtime_min` INT NOT NULL DEFAULT 0,
        `playtime_paid` INT NOT NULL DEFAULT 0,
        `missions` LONGTEXT NULL,
        PRIMARY KEY (`license`, `day`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],

    [[CREATE TABLE IF NOT EXISTS `baasha_events_return` (
        `license` VARCHAR(64) NOT NULL,
        `coords` LONGTEXT NULL,
        `expires_at` INT UNSIGNED NOT NULL DEFAULT 0,
        PRIMARY KEY (`license`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],

    [[CREATE TABLE IF NOT EXISTS `baasha_events_settings` (
        `k` VARCHAR(48) NOT NULL,
        `v` LONGTEXT NULL,
        PRIMARY KEY (`k`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],
}

local function query(sql, params)
    if type(MySQL) ~= 'table' or type(MySQL.query) ~= 'table' then return nil end
    local ok, result = pcall(MySQL.query.await, sql, params or {})
    if not ok then
        DB.error = tostring(result)
        BE.Debug('query failed: ' .. tostring(result))
        return nil
    end
    return result
end
DB.Query = query

local function scalar(sql, params)
    local rows = query(sql, params)
    if type(rows) ~= 'table' or #rows == 0 then return nil end
    local row = rows[1]
    if type(row) ~= 'table' then return nil end
    for _, value in pairs(row) do return value end
    return nil
end
DB.Scalar = scalar

--- Wait (inside a thread) until the tables are ready.
---@param timeoutMs number|nil
---@return boolean
function DB.Wait(timeoutMs)
    local deadline = GetGameTimer() + (tonumber(timeoutMs) or 20000)
    while not DB.ready and GetGameTimer() < deadline do Wait(100) end
    return DB.ready
end

-- ── settings ─────────────────────────────────────────────────────────────────────────────────
function DB.LoadSettings()
    DB.settings = {}
    local rows = query('SELECT `k`, `v` FROM `baasha_events_settings`')
    if type(rows) == 'table' then
        for index = 1, #rows do
            local row = rows[index]
            -- 2026-12-22: decode plain values too (true, 30, "03:00"); BE.Decode keeps only tables,
            -- which turned every on/off setting into the text "true" after a restart
            local ok, value = pcall(json.decode, tostring(row.v or ''))
            if not ok then value = nil end
            if value == nil then
                -- a value that is not JSON (an old row, a hand edit) is kept as text
                value = tostring(row.v or '')
            end
            DB.settings[tostring(row.k)] = value
        end
    end
    return DB.settings
end

---@param key string
---@param fallback any
---@return any
function DB.SettingsGet(key, fallback)
    local value = DB.settings[key]
    if value == nil then return fallback end
    return value
end

---@param key string
---@param value any
function DB.SettingsSet(key, value)
    DB.settings[key] = value
    query('INSERT INTO `baasha_events_settings` (`k`, `v`) VALUES (?, ?) ' ..
        'ON DUPLICATE KEY UPDATE `v` = VALUES(`v`)', { tostring(key), BE.Json(value) })
end

-- ── season ───────────────────────────────────────────────────────────────────────────────────
--- The season row, created on first start.
---@return table
function DB.Season()
    local season = DB.SettingsGet('season', nil)
    if type(season) ~= 'table' then
        local now = os.time()
        season = {
            number = 1,
            startedAt = now,
            endsAt = now + ((Config.Season.days or 30) * 86400),
        }
        DB.SettingsSet('season', season)
    end
    if type(season.number) ~= 'number' then season.number = 1 end
    if type(season.startedAt) ~= 'number' then season.startedAt = os.time() end
    if type(season.endsAt) ~= 'number' then season.endsAt = season.startedAt + ((Config.Season.days or 30) * 86400) end
    return season
end

---@param season table
function DB.SetSeason(season)
    DB.SettingsSet('season', season)
end

-- ── definitions ──────────────────────────────────────────────────────────────────────────────
---@return table
function DB.DefsAll()
    local rows = query('SELECT * FROM `baasha_events_defs` ORDER BY `id` ASC')
    local out = {}
    if type(rows) ~= 'table' then return out end
    for index = 1, #rows do
        local row = rows[index]
        local settings = BE.Decode(row.settings, {})
        local points = BE.Decode(row.points, {})
        out[#out + 1] = {
            id = tonumber(row.id) or 0,
            name = BE.Trim(row.name, 64),
            type = tostring(row.type or ''),
            difficulty = tostring(row.difficulty or 'normal'),
            enabled = tonumber(row.enabled) == 1,
            settings = type(settings) == 'table' and settings or {},
            points = type(points) == 'table' and points or {},
            created_by = tostring(row.created_by or ''),
            updated_at = tonumber(row.updated_at) or 0,
        }
    end
    return out
end

---@param id number
---@return table|nil
function DB.DefGet(id)
    local rows = query('SELECT * FROM `baasha_events_defs` WHERE `id` = ? LIMIT 1', { tonumber(id) or 0 })
    if type(rows) ~= 'table' or #rows == 0 then return nil end
    local row = rows[1]
    local settings = BE.Decode(row.settings, {})
    local points = BE.Decode(row.points, {})
    return {
        id = tonumber(row.id) or 0,
        name = BE.Trim(row.name, 64),
        type = tostring(row.type or ''),
        difficulty = tostring(row.difficulty or 'normal'),
        enabled = tonumber(row.enabled) == 1,
        settings = type(settings) == 'table' and settings or {},
        points = type(points) == 'table' and points or {},
        created_by = tostring(row.created_by or ''),
        updated_at = tonumber(row.updated_at) or 0,
    }
end

---@param def table
---@return number|nil inserted id
function DB.DefInsert(def)
    local ok = query('INSERT INTO `baasha_events_defs` (`name`, `type`, `difficulty`, `enabled`, ' ..
        '`settings`, `points`, `created_by`, `updated_at`) VALUES (?, ?, ?, ?, ?, ?, ?, ?)', {
        BE.Trim(def.name, 64), tostring(def.type or ''), tostring(def.difficulty or 'normal'),
        def.enabled == false and 0 or 1, BE.Json(def.settings or {}), BE.Json(def.points or {}),
        BE.Trim(def.created_by, 64), os.time(),
    })
    if type(ok) == 'number' then return ok end
    if type(ok) ~= 'table' then return nil end
    return tonumber(ok.insertId) or tonumber(ok.insert_id)
end

---@param def table
---@return boolean
function DB.DefUpdate(def)
    local id = tonumber(def.id) or 0
    if id <= 0 then return false end
    query('UPDATE `baasha_events_defs` SET `name` = ?, `type` = ?, `difficulty` = ?, `enabled` = ?, ' ..
        '`settings` = ?, `points` = ?, `updated_at` = ? WHERE `id` = ?', {
        BE.Trim(def.name, 64), tostring(def.type or ''), tostring(def.difficulty or 'normal'),
        def.enabled == false and 0 or 1, BE.Json(def.settings or {}), BE.Json(def.points or {}),
        os.time(), id,
    })
    return true
end

---@param id number
---@return boolean
function DB.DefDelete(id)
    local ok = query('DELETE FROM `baasha_events_defs` WHERE `id` = ?', { tonumber(id) or 0 })
    return ok ~= nil
end

---@return number
function DB.DefCount()
    return tonumber(scalar('SELECT COUNT(*) AS total FROM `baasha_events_defs`')) or 0
end

-- ── schedule ─────────────────────────────────────────────────────────────────────────────────
---@return table
function DB.ScheduleAll()
    local rows = query('SELECT * FROM `baasha_events_schedule` ORDER BY `day` ASC, `time` ASC')
    local out = {}
    if type(rows) ~= 'table' then return out end
    for index = 1, #rows do
        local row = rows[index]
        out[#out + 1] = {
            id = tonumber(row.id) or 0,
            day = tonumber(row.day) or 0,
            time = tostring(row.time or '20:00'),
            def_id = tonumber(row.def_id) or 0,
            enabled = tonumber(row.enabled) == 1,
        }
    end
    return out
end

---@param booking table
---@return boolean
function DB.ScheduleInsert(booking)
    local ok = query('INSERT INTO `baasha_events_schedule` (`day`, `time`, `def_id`, `enabled`) VALUES (?, ?, ?, ?)', {
        tonumber(booking.day) or 0, tostring(booking.time or '20:00'), tonumber(booking.def_id) or 0,
        booking.enabled == false and 0 or 1,
    })
    return ok ~= nil
end

---@param id number
---@param enabled boolean
---@return boolean
function DB.ScheduleSetEnabled(id, enabled)
    query('UPDATE `baasha_events_schedule` SET `enabled` = ? WHERE `id` = ?', { enabled and 1 or 0, tonumber(id) or 0 })
    return true
end

---@param id number
---@return boolean
function DB.ScheduleDelete(id)
    local ok = query('DELETE FROM `baasha_events_schedule` WHERE `id` = ?', { tonumber(id) or 0 })
    return ok ~= nil
end

-- ── results ──────────────────────────────────────────────────────────────────────────────────
---@param rows table list of { run_id, def_id, type, license, char_name, place, team, time_ms, score, reward, xp, season }
---@return boolean
function DB.ResultsInsert(rows)
    if type(rows) ~= 'table' or #rows == 0 then return true end
    local now = os.time()
    for index = 1, #rows do
        local row = rows[index]
        query('INSERT INTO `baasha_events_results` (`run_id`, `def_id`, `type`, `license`, `char_name`, ' ..
            '`place`, `team`, `time_ms`, `score`, `reward`, `xp`, `season`, `created_at`) ' ..
            'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)', {
            BE.Trim(row.run_id, 48), tonumber(row.def_id) or 0, tostring(row.type or ''),
            BE.Trim(row.license, 64), BE.Trim(row.char_name, 96), tonumber(row.place) or 0,
            BE.Trim(row.team, 16), tonumber(row.time_ms) or 0, tonumber(row.score) or 0,
            BE.Json(row.reward or {}), tonumber(row.xp) or 0, tonumber(row.season) or 0, now,
        })
    end
    return true
end

--- The last N results, newest first.
---@param limit number|nil
---@return table
function DB.ResultsRecent(limit)
    local rows = query('SELECT `run_id`, `def_id`, `type`, `char_name`, `place`, `team`, `time_ms`, `score`, ' ..
        '`xp`, `created_at` FROM `baasha_events_results` ORDER BY `id` DESC LIMIT ?',
        { math.max(1, math.min(500, tonumber(limit) or 100)) })
    return type(rows) == 'table' and rows or {}
end

--- Leaderboard rows grouped per license and type.
--- period: 'week' | 'season' | 'all'
---@param period string
---@return table
function DB.ResultsBoard(period)
    local where, params = '', {}
    if period == 'week' then
        local now = os.date('*t')
        local dayOffset = (tonumber(now.wday) or 1) - 2
        if dayOffset < 0 then dayOffset = 6 end
        local start = BE.DayStart() - (dayOffset * 86400)
        where = 'WHERE `created_at` >= ?'
        params = { start }
    elseif period == 'season' then
        local season = DB.Season()
        where = 'WHERE `season` = ? AND `created_at` >= ?'
        params = { tonumber(season.number) or 1, tonumber(season.startedAt) or 0 }
    end

    local rows = query('SELECT `license`, `char_name`, `type`, COUNT(*) AS `entries`, ' ..
        'SUM(CASE `place` WHEN 1 THEN 10 WHEN 2 THEN 7 WHEN 3 THEN 5 WHEN 4 THEN 2 WHEN 5 THEN 2 ELSE 1 END) AS `points` ' ..
        'FROM `baasha_events_results` ' .. where .. ' GROUP BY `license`, `char_name`, `type` ' ..
        'ORDER BY `points` DESC, `entries` ASC LIMIT 2000', params)
    return type(rows) == 'table' and rows or {}
end

--- One player's best times and counts.
---@param license string
---@return table
function DB.ResultsMine(license)
    local rows = query('SELECT `type`, MIN(NULLIF(`time_ms`, 0)) AS `best`, COUNT(*) AS `entries` ' ..
        'FROM `baasha_events_results` WHERE `license` = ? GROUP BY `type`', { tostring(license or '') })
    return type(rows) == 'table' and rows or {}
end

-- ── players ──────────────────────────────────────────────────────────────────────────────────
---@param license string
---@return table|nil
function DB.PlayerLoad(license)
    local rows = query('SELECT * FROM `baasha_events_players` WHERE `license` = ? LIMIT 1', { tostring(license or '') })
    if type(rows) ~= 'table' or #rows == 0 then return nil end
    local row = rows[1]
    return {
        license = tostring(row.license or ''),
        char_name = tostring(row.char_name or ''),
        xp = tonumber(row.xp) or 0,
        level = tonumber(row.level) or 1,
        season_points = tonumber(row.season_points) or 0,
        season = tonumber(row.season) or 1,
        streak_days = tonumber(row.streak_days) or 0,
        streak_last = tostring(row.streak_last or ''),
        badges = BE.Decode(row.badges, {}),
        title = tostring(row.title or ''),
        joined = tonumber(row.joined) or 0,
        wins = tonumber(row.wins) or 0,
        best = BE.Decode(row.best, {}),
        updated_at = tonumber(row.updated_at) or 0,
    }
end

---@param player table
---@return boolean
function DB.PlayerSave(player)
    if type(player) ~= 'table' or type(player.license) ~= 'string' or player.license == '' then return false end
    query('INSERT INTO `baasha_events_players` (`license`, `char_name`, `xp`, `level`, `season_points`, `season`, ' ..
        '`streak_days`, `streak_last`, `badges`, `title`, `joined`, `wins`, `best`, `updated_at`) ' ..
        'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?) ' ..
        'ON DUPLICATE KEY UPDATE `char_name` = VALUES(`char_name`), `xp` = VALUES(`xp`), ' ..
        '`level` = VALUES(`level`), `season_points` = VALUES(`season_points`), `season` = VALUES(`season`), ' ..
        '`streak_days` = VALUES(`streak_days`), `streak_last` = VALUES(`streak_last`), ' ..
        '`badges` = VALUES(`badges`), `title` = VALUES(`title`), `joined` = VALUES(`joined`), ' ..
        '`wins` = VALUES(`wins`), `best` = VALUES(`best`), `updated_at` = VALUES(`updated_at`)', {
        player.license, BE.Trim(player.char_name, 96), math.floor(player.xp or 0), math.floor(player.level or 1),
        math.floor(player.season_points or 0), math.floor(player.season or 1),
        math.floor(player.streak_days or 0), (player.streak_last ~= '' and player.streak_last) or nil,
        BE.Json(player.badges or {}), BE.Trim(player.title, 48), math.floor(player.joined or 0),
        math.floor(player.wins or 0), BE.Json(player.best or {}), os.time(),
    })
    return true
end

--- Save a player without yielding (safe inside onResourceStop).
---@param player table
---@return boolean
function DB.PlayerSaveAsync(player)
    if type(player) ~= 'table' or type(player.license) ~= 'string' or player.license == '' then return false end
    if type(MySQL) ~= 'table' or type(MySQL.update) ~= 'function' then return false end
    MySQL.update('INSERT INTO `baasha_events_players` (`license`, `char_name`, `xp`, `level`, `season_points`, ' ..
        '`season`, `streak_days`, `streak_last`, `badges`, `title`, `joined`, `wins`, `best`, `updated_at`) ' ..
        'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?) ' ..
        'ON DUPLICATE KEY UPDATE `char_name` = VALUES(`char_name`), `xp` = VALUES(`xp`), ' ..
        '`level` = VALUES(`level`), `season_points` = VALUES(`season_points`), `season` = VALUES(`season`), ' ..
        '`streak_days` = VALUES(`streak_days`), `streak_last` = VALUES(`streak_last`), ' ..
        '`badges` = VALUES(`badges`), `title` = VALUES(`title`), `joined` = VALUES(`joined`), ' ..
        '`wins` = VALUES(`wins`), `best` = VALUES(`best`), `updated_at` = VALUES(`updated_at`)', {
        player.license, BE.Trim(player.char_name, 96), math.floor(player.xp or 0), math.floor(player.level or 1),
        math.floor(player.season_points or 0), math.floor(player.season or 1),
        math.floor(player.streak_days or 0), (player.streak_last ~= '' and player.streak_last) or nil,
        BE.Json(player.badges or {}), BE.Trim(player.title, 48), math.floor(player.joined or 0),
        math.floor(player.wins or 0), BE.Json(player.best or {}), os.time(),
    })
    return true
end

--- Save a daily row without yielding.
---@param license string
---@param day string
---@param data table
---@return boolean
function DB.DailySaveAsync(license, day, data)
    if type(license) ~= 'string' or license == '' then return false end
    if type(MySQL) ~= 'table' or type(MySQL.update) ~= 'function' then return false end
    data = type(data) == 'table' and data or {}
    MySQL.update('INSERT INTO `baasha_events_daily` (`license`, `day`, `money`, `items`, `playtime_min`, ' ..
        '`playtime_paid`, `missions`) VALUES (?, ?, ?, ?, ?, ?, ?) ' ..
        'ON DUPLICATE KEY UPDATE `money` = VALUES(`money`), `items` = VALUES(`items`), ' ..
        '`playtime_min` = VALUES(`playtime_min`), `playtime_paid` = VALUES(`playtime_paid`), ' ..
        '`missions` = VALUES(`missions`)', {
        license, tostring(day), math.floor(data.money or 0), math.floor(data.items or 0),
        math.floor(data.playtime_min or 0), math.floor(data.playtime_paid or 0), BE.Json(data.missions or {}),
    })
    return true
end

---@param seasonNumber number
---@return table
function DB.PlayersTopSeason(seasonNumber)
    local rows = query('SELECT `license`, `char_name`, `season_points`, `title` FROM `baasha_events_players` ' ..
        'WHERE `season` = ? AND `season_points` > 0 ORDER BY `season_points` DESC LIMIT 3',
        { tonumber(seasonNumber) or 1 })
    return type(rows) == 'table' and rows or {}
end

-- ── daily ────────────────────────────────────────────────────────────────────────────────────
---@param license string
---@param day string
---@return table
function DB.DailyLoad(license, day)
    local rows = query('SELECT * FROM `baasha_events_daily` WHERE `license` = ? AND `day` = ? LIMIT 1',
        { tostring(license or ''), tostring(day) })
    if type(rows) ~= 'table' or #rows == 0 then
        return { money = 0, items = 0, playtime_min = 0, playtime_paid = 0, missions = {} }
    end
    local row = rows[1]
    return {
        money = tonumber(row.money) or 0,
        items = tonumber(row.items) or 0,
        playtime_min = tonumber(row.playtime_min) or 0,
        playtime_paid = tonumber(row.playtime_paid) or 0,
        missions = BE.Decode(row.missions, {}),
    }
end

---@param license string
---@param day string
---@param data table
---@return boolean
function DB.DailySave(license, day, data)
    if type(license) ~= 'string' or license == '' then return false end
    data = type(data) == 'table' and data or {}
    query('INSERT INTO `baasha_events_daily` (`license`, `day`, `money`, `items`, `playtime_min`, ' ..
        '`playtime_paid`, `missions`) VALUES (?, ?, ?, ?, ?, ?, ?) ' ..
        'ON DUPLICATE KEY UPDATE `money` = VALUES(`money`), `items` = VALUES(`items`), ' ..
        '`playtime_min` = VALUES(`playtime_min`), `playtime_paid` = VALUES(`playtime_paid`), ' ..
        '`missions` = VALUES(`missions`)', {
        license, tostring(day), math.floor(data.money or 0), math.floor(data.items or 0),
        math.floor(data.playtime_min or 0), math.floor(data.playtime_paid or 0), BE.Json(data.missions or {}),
    })
    return true
end

-- ── saved position for reconnecting players ──────────────────────────────────────────────────
---@param license string
---@param coords table
function DB.ReturnSet(license, coords)
    query('INSERT INTO `baasha_events_return` (`license`, `coords`, `expires_at`) VALUES (?, ?, ?) ' ..
        'ON DUPLICATE KEY UPDATE `coords` = VALUES(`coords`), `expires_at` = VALUES(`expires_at`)', {
        tostring(license or ''), BE.Json(coords), os.time() + ((Config.ReturnMinutes or 60) * 60),
    })
end

---@param license string
---@return table|nil
function DB.ReturnGet(license)
    local rows = query('SELECT `coords`, `expires_at` FROM `baasha_events_return` WHERE `license` = ? LIMIT 1',
        { tostring(license or '') })
    if type(rows) ~= 'table' or #rows == 0 then return nil end
    local row = rows[1]
    if (tonumber(row.expires_at) or 0) < os.time() then
        DB.ReturnClear(license)
        return nil
    end
    local coords = BE.Decode(row.coords, nil)
    if type(coords) ~= 'table' or not BE.ValidCoords(coords) then return nil end
    return coords
end

---@param license string
function DB.ReturnClear(license)
    query('DELETE FROM `baasha_events_return` WHERE `license` = ?', { tostring(license or '') })
end

--- Drop every saved position that has expired.
function DB.ReturnCleanup()
    query('DELETE FROM `baasha_events_return` WHERE `expires_at` < ?', { os.time() })
end

-- ── defaults ─────────────────────────────────────────────────────────────────────────────────
function DB.SeedDefaults()
    if DB.DefCount() > 0 then return end
    local events = Config.DefaultEvents or {}
    for index = 1, #events do
        local entry = events[index]
        local def = EventTypes.Get(entry.type)
        if def then
            DB.DefInsert({
                name = entry.name,
                type = entry.type,
                difficulty = entry.difficulty or def.difficulty,
                enabled = true,
                settings = entry.settings or {},
                points = entry.points or {},
                created_by = 'install',
            })
        end
    end
    print(('^3[baasha_events]^7 %d starter events written to the database.'):format(#events))
end

-- ── start ────────────────────────────────────────────────────────────────────────────────────
function DB.Init()
    if DB.ready then return end
    if type(MySQL) ~= 'table' then
        print('^1[baasha_events]^7 oxmysql is not running, the database is off. Fix it and restart the resource.')
        return
    end

    for index = 1, #TABLES do
        local ok, err = pcall(MySQL.query.await, TABLES[index])
        if not ok then
            print(('^1[baasha_events]^7 table %d failed: %s^7'):format(index, tostring(err)))
        end
    end

    DB.LoadSettings()
    for key, value in pairs(Config.SettingsDefaults or {}) do
        if DB.settings[key] == nil then DB.SettingsSet(key, value) end
    end
    DB.Season()
    DB.SeedDefaults()
    DB.ReturnCleanup()
    DB.ready = true
    BE.Debug('database ready')
    TriggerEvent('baasha_events:server:dbReady')
end

CreateThread(function()
    local deadline = GetGameTimer() + 60000
    while GetGameTimer() < deadline do
        if GetResourceState('oxmysql') == 'started' then
            DB.Init()
            if DB.ready then return end
        end
        Wait(500)
    end
end)
