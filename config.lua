-- FILE: config.lua
-- Baasha Studio — baasha_events — shared settings. This file is downloaded by every player,
-- so it never contains a webhook or a secret: those live in config_server.lua.

Config = {}

Config.Debug = false                 -- prints one console line per run state change and per reward
Config.Locale = 'en'                 -- locales/*.lua
Config.Currency = '$'                -- only used to format text, the money is real money

-- ── runs ────────────────────────────────────────────────────────────────────────────────────────
Config.MaxParallelRuns = 2           -- one auto event plus one admin event out of the box
Config.BucketRange = { min = 7000, max = 7099 }
Config.NoticeSeconds = 120           -- the notice phase before an event starts (2 minutes)
Config.ResultsSeconds = 8            -- how long the results screen stays up
Config.JoinKey = 'F7'
Config.ReturnMinutes = 60            -- how long a saved position is kept for a reconnecting player
Config.MinOnlineToRun = 2            -- a scheduled event needs this many players online

-- ── security (the server decides, the client only reports) ─────────────────────────────────────
Config.SpotDistance = {              -- how far the server accepts a report from
    default = 6.0,                   -- on foot
    vehicle = 15.0,
    air = 25.0,
    area = 30.0,
    npc = 12.0,
}
Config.MaxSpeed = {                  -- metres per second, used for the "impossible travel" check
    car = 90.0,
    air = 120.0,
    boat = 45.0,
    bike = 25.0,
    foot = 12.0,
}
Config.SpeedTolerance = 1.45         -- 45% over the max speed is still accepted (ramps, ping, hills)
Config.BadReportsBeforeFlag = 3      -- after this many impossible reports the bridge is told and the player is out
Config.ActionRateLimit = { maxCalls = 30, perMs = 10000 }
Config.JoinRateLimit = { maxCalls = 6, perMs = 10000 }

-- ── scheduler ──────────────────────────────────────────────────────────────────────────────────
Config.AutoInterval = 30             -- minutes between auto events
Config.QuietHours = { enabled = false, from = '03:00', to = '09:00' }
Config.NoRepeatWithin = 3            -- never repeat one of the last N events
Config.DifficultyMix = {             -- which difficulties may start, by players online
    { minOnline = 0, maxOnline = 5, allowed = { normal = true } },
    { minOnline = 6, maxOnline = 15, allowed = { normal = true, hard = true } },
    { minOnline = 16, maxOnline = 9999, allowed = { normal = true, hard = true, veryhard = true } },
}

-- ── teams ──────────────────────────────────────────────────────────────────────────────────────
Config.Teams = {
    names = { 'Team A', 'Team B' },
    colours = { '#3b82f6', '#ef4444' },  -- blips and markers (the HUD uses the theme colours)
    respawnSeconds = 8,
    friendlyFire = false,
}

-- ── combat ─────────────────────────────────────────────────────────────────────────────────────
Config.Combat = {
    downedHealth = 105,              -- below this a player is "downed", not dead
    npcCap = 25,                     -- hard cap of event NPCs per run
    despawnDistance = 220.0,         -- an NPC farther than this from every player is removed
}

-- ── progress ───────────────────────────────────────────────────────────────────────────────────
Config.XP = {
    join = 15,                       -- XP for joining an event
    perPlace = { [1] = 120, [2] = 80, [3] = 60 },
    finished = 35,                   -- everyone else who finished
    participation = 10,              -- joined but did not finish
}

Config.Level = {
    base = 100,                      -- xp needed for level 2 = base * 1 ^ exponent
    exponent = 1.5,
    maxLevel = 100,
}

Config.LevelRewards = {              -- one reward list per reached level
    [5] = { { type = 'money', account = 'bank', amount = 5000 }, { type = 'xp', amount = 100 } },
    [10] = { { type = 'money', account = 'bank', amount = 15000 } },
    [25] = { { type = 'money', account = 'bank', amount = 50000 } },
    [50] = { { type = 'money', account = 'bank', amount = 100000 } },
    [100] = { { type = 'money', account = 'bank', amount = 250000 } },
}

Config.DailyCaps = {
    money = 25000,                   -- event money per license per day
    items = 10,                      -- reward items per license per day
}

Config.Playtime = {
    activeWindowMinutes = 10,        -- moved in the last 10 minutes = active
    minMeters = 3.0,                 -- how far the server coords must move
    rewardEveryMinutes = 60,         -- one reward per 60 active minutes
    maxPerDay = 8,
    reward = { { type = 'money', account = 'bank', amount = 1000 }, { type = 'xp', amount = 50 } },
}

Config.Streak = {
    activeMinutesPerDay = 20,        -- a day only counts after 20 active minutes
    rewards = {
        [3] = { { type = 'money', account = 'bank', amount = 3000 }, { type = 'xp', amount = 75 } },
        [7] = { { type = 'money', account = 'bank', amount = 10000 }, { type = 'xp', amount = 200 } },
        [14] = { { type = 'money', account = 'bank', amount = 25000 }, { type = 'xp', amount = 400 } },
        [30] = { { type = 'money', account = 'bank', amount = 75000 }, { type = 'xp', amount = 1000 } },
    },
}

Config.Missions = {
    { id = 'join_two', metric = 'events_joined', goal = 2, icon = 'fas fa-ticket-alt',
      reward = { { type = 'money', account = 'bank', amount = 2000 } }, xp = 100 },
    { id = 'finish_race', metric = 'races_finished', goal = 1, icon = 'fas fa-flag-checkered',
      reward = { { type = 'money', account = 'bank', amount = 2500 } }, xp = 120 },
    { id = 'win_any', metric = 'wins', goal = 1, icon = 'fas fa-trophy',
      reward = { { type = 'money', account = 'bank', amount = 5000 } }, xp = 150 },
    { id = 'deliver_ten', metric = 'parcels', goal = 10, icon = 'fas fa-box',
      reward = { { type = 'money', account = 'bank', amount = 3000 } }, xp = 120 },
    { id = 'play_hour', metric = 'active_minutes', goal = 60, icon = 'fas fa-clock',
      reward = { { type = 'money', account = 'bank', amount = 4000 } }, xp = 100 },
    { id = 'survive_waves', metric = 'waves', goal = 3, icon = 'fas fa-skull',
      reward = { { type = 'money', account = 'bank', amount = 3500 } }, xp = 130 },
    { id = 'catch_fish', metric = 'fish', goal = 5, icon = 'fas fa-fish',
      reward = { { type = 'money', account = 'bank', amount = 2000 } }, xp = 90 },
    { id = 'find_treasure', metric = 'treasures', goal = 3, icon = 'fas fa-gem',
      reward = { { type = 'money', account = 'bank', amount = 3000 } }, xp = 110 },
}

Config.MissionsPerDay = 3
Config.MissionsEnabled = true

Config.Badges = {
    { id = 'first_win', icon = 'fas fa-medal', rule = 'wins', value = 1 },
    { id = 'ten_wins', icon = 'fas fa-crown', rule = 'wins', value = 10 },
    { id = 'fifty_events', icon = 'fas fa-star', rule = 'events', value = 50 },
    { id = 'all_difficulties', icon = 'fas fa-layer-group', rule = 'all_difficulties' },
    { id = 'streak_7', icon = 'fas fa-fire', rule = 'streak', value = 7 },
    { id = 'level_25', icon = 'fas fa-bolt', rule = 'level', value = 25 },
    { id = 'season_top3', icon = 'fas fa-crown', rule = 'season_top3' },
    { id = 'century', icon = 'fas fa-infinity', rule = 'events', value = 100 },
}

Config.Season = {
    days = 30,
    title = 'Season %{number}',
    rewards = {
        [1] = { { type = 'money', account = 'bank', amount = 150000 }, { type = 'xp', amount = 1000 } },
        [2] = { { type = 'money', account = 'bank', amount = 75000 }, { type = 'xp', amount = 500 } },
        [3] = { { type = 'money', account = 'bank', amount = 40000 }, { type = 'xp', amount = 250 } },
    },
}

-- ── what the admin panel can change (stored in baasha_events_settings, survives restarts) ──────
Config.SettingsDefaults = {
    auto = true,
    interval = Config.AutoInterval,       -- minutes
    notice = Config.NoticeSeconds,        -- seconds
    resultsSeconds = Config.ResultsSeconds,
    quietHours = false,
    quietFrom = '03:00',
    quietTo = '09:00',
    noRepeat = Config.NoRepeatWithin,
    minOnline = Config.MinOnlineToRun,
    maxParallel = Config.MaxParallelRuns,
    missionsEnabled = true,
    moneyCap = Config.DailyCaps.money,
    itemsCap = Config.DailyCaps.items,
    playtimeReward = 1000,
    playtimeEnabled = true,
    streakEnabled = true,
    levelRewards = true,
    autoDifficulty = true,                -- use Config.DifficultyMix
    discordAnnounce = true,
    discordResults = true,
}

-- ── phone ─────────────────────────────────────────────────────────────────────────────────────
Config.Phone = {
    appId = 'events',
    label = 'Events',
    page = 'nui://baasha_events/html/phone/index.html',
    icon = 'nui://baasha_events/html/img/app.png',   -- our logo on a square tile
}

-- ── a first event for every type, inserted only when the defs table is empty ───────────────────
-- Every coordinate below is on a road, a path, water or open ground, but they are a starting
-- point: rebuild them with the in-world builder for the best result (see README.md).

do
    local function P(kind, x, y, z, extra)
        local point = { kind = kind, x = x + 0.0, y = y + 0.0, z = z + 0.0, heading = 0.0 }
        if type(extra) == 'table' then
            for key, value in pairs(extra) do point[key] = value end
        end
        return point
    end

    Config.DefaultEvents = {
        {
            key = 'delivery_parcel_rush', name = 'Parcel Rush', type = 'delivery', difficulty = 'normal',
            points = {
                P('start', 215.0, -810.0, 30.0, { heading = 90.0 }),
                P('depot', 268.0, -1024.0, 29.0),
                P('drop', 300.0, -1500.0, 30.0),
                P('drop', -200.0, -1200.0, 30.0),
                P('drop', 700.0, -800.0, 27.0),
                P('drop', 120.0, -600.0, 33.0),
                P('drop', -1000.0, -900.0, 18.0),
                P('drop', 500.0, -2000.0, 25.0),
            },
        },
        {
            key = 'hiking_chiliad', name = 'Chiliad Trail', type = 'hiking', difficulty = 'normal',
            points = {
                P('start', -1750.0, 2900.0, 45.0),
                P('checkpoint', -1900.0, 2820.0, 90.0),
                P('checkpoint', -2020.0, 2740.0, 180.0),
                P('checkpoint', -2080.0, 2680.0, 300.0),
                P('checkpoint', -2130.0, 2720.0, 380.0),
                P('finish', -2160.0, 2760.0, 450.0),
            },
        },
        {
            key = 'cycle_vespucci', name = 'Vespucci Cycle', type = 'cycle_race', difficulty = 'normal',
            points = {
                P('grid', -1300.0, -1500.0, 4.0, { heading = 180.0 }),
                P('checkpoint', -1240.0, -1620.0, 4.0),
                P('checkpoint', -1100.0, -1720.0, 5.0),
                P('checkpoint', -1000.0, -1600.0, 6.0),
                P('checkpoint', -1120.0, -1380.0, 7.0),
                P('finish', -1290.0, -1470.0, 4.0),
            },
        },
        {
            key = 'treasure_legion', name = 'Legion Treasure', type = 'treasure', difficulty = 'normal',
            points = {
                P('start', 215.0, -810.0, 30.0, { heading = 0.0 }),
                P('area', 215.0, -810.0, 30.0, { radius = 260.0 }),
                P('treasure', 260.0, -900.0, 30.0),
                P('treasure', 60.0, -760.0, 30.0),
                P('treasure', 400.0, -700.0, 30.0),
                P('treasure', -100.0, -980.0, 30.0),
                P('treasure', 150.0, -1200.0, 30.0),
                P('treasure', 520.0, -1050.0, 30.0),
                P('treasure', -300.0, -800.0, 30.0),
                P('treasure', 320.0, -500.0, 30.0),
            },
        },
        {
            key = 'fishing_pier', name = 'Pier Fishing', type = 'fishing', difficulty = 'normal',
            points = {
                P('start', -1850.0, -1250.0, 9.0, { heading = 180.0 }),
                P('zone', -1820.0, -1360.0, 0.0),
                P('zone', -1980.0, -1210.0, 0.0),
                P('zone', -1700.0, -1620.0, 0.0),
            },
        },
        {
            key = 'photo_downtown', name = 'Downtown Photo Hunt', type = 'photo_hunt', difficulty = 'normal',
            points = {
                P('start', 215.0, -810.0, 30.0),
                P('target', 260.0, -1200.0, 30.0, { heading = 90.0 }),
                P('target', -200.0, -900.0, 25.0, { heading = 270.0 }),
                P('target', 425.0, -979.0, 30.0, { heading = 0.0 }),
                P('target', 700.0, -700.0, 40.0, { heading = 180.0 }),
                P('target', -1000.0, -400.0, 30.0, { heading = 45.0 }),
                P('target', 100.0, -1700.0, 30.0, { heading = 135.0 }),
            },
        },
        {
            key = 'car_city_sprint', name = 'City Sprint', type = 'car_race', difficulty = 'hard',
            points = {
                P('grid', -1037.0, -2737.0, 14.0, { heading = 0.0 }),
                P('checkpoint', -1300.0, -2200.0, 14.0),
                P('checkpoint', -1300.0, -1200.0, 9.0),
                P('checkpoint', -500.0, -1000.0, 30.0),
                P('checkpoint', 400.0, -1200.0, 30.0),
                P('checkpoint', 900.0, -800.0, 26.0),
                P('finish', -1000.0, -2700.0, 14.0),
            },
        },
        {
            key = 'offroad_sandy', name = 'Sandy Offroad', type = 'offroad_race', difficulty = 'hard',
            points = {
                P('grid', 1900.0, 3800.0, 32.0, { heading = 250.0 }),
                P('checkpoint', 1500.0, 3400.0, 40.0),
                P('checkpoint', 1000.0, 3000.0, 45.0),
                P('checkpoint', 700.0, 2500.0, 55.0),
                P('checkpoint', 1300.0, 2200.0, 60.0),
                P('checkpoint', 1800.0, 2800.0, 45.0),
                P('finish', 1950.0, 3700.0, 32.0),
            },
        },
        {
            key = 'boat_ocean', name = 'Ocean Run', type = 'boat_race', difficulty = 'hard',
            points = {
                P('grid', -2000.0, -2000.0, 0.0, { heading = 90.0 }),
                P('checkpoint', -2500.0, -1600.0, 0.0),
                P('checkpoint', -3000.0, -2000.0, 0.0),
                P('checkpoint', -2800.0, -2600.0, 0.0),
                P('checkpoint', -2200.0, -2400.0, 0.0),
                P('finish', -1980.0, -2050.0, 0.0),
            },
        },
        {
            key = 'air_sandy', name = 'Sandy Air Show', type = 'air_race', difficulty = 'hard',
            points = {
                P('grid', 1747.0, 3273.0, 40.0, { heading = 0.0 }),
                P('ring', 1747.0, 5000.0, 140.0, { height = 140.0 }),
                P('ring', 2500.0, 5000.0, 190.0, { height = 190.0 }),
                P('ring', 2500.0, 3200.0, 200.0, { height = 200.0 }),
                P('ring', 1200.0, 2600.0, 170.0, { height = 170.0 }),
                P('finish', 1747.0, 3400.0, 90.0),
            },
        },
        {
            key = 'trucking_docks', name = 'Docks Haul', type = 'trucking', difficulty = 'hard',
            points = {
                P('start', 1200.0, -3000.0, 6.0, { heading = 90.0 }),
                P('trailer', 1000.0, -2900.0, 6.0),
                P('drop', 700.0, -2500.0, 6.0),
                P('drop', 100.0, -900.0, 30.0),
                P('drop', 1700.0, 4800.0, 42.0),
            },
        },
        {
            key = 'save_npc_pillbox', name = 'Save the Runner', type = 'save_npc', difficulty = 'hard',
            points = {
                P('start', 200.0, -900.0, 30.0),
                P('area', 500.0, -1200.0, 30.0, { radius = 300.0 }),
                P('npc', 430.0, -1300.0, 30.0),
                P('npc', 600.0, -1100.0, 30.0),
                P('npc', 380.0, -1000.0, 30.0),
                P('hospital', 330.0, -590.0, 43.0),
            },
        },
        {
            key = 'heist_pacific', name = 'Pacific Score', type = 'heist', difficulty = 'veryhard',
            points = {
                P('start_a', 240.0, -1030.0, 30.0),
                P('start_b', 415.0, -1030.0, 30.0),
                P('vault', 270.0, -950.0, 30.0),
                P('loot', 230.0, -900.0, 30.0),
                P('loot', 310.0, -900.0, 30.0),
                P('escape', 1200.0, -2200.0, 30.0),
            },
        },
        {
            key = 'convoy_route', name = 'Armoured Convoy', type = 'convoy', difficulty = 'veryhard',
            points = {
                P('start', -1500.0, -500.0, 30.0),
                P('route', -1000.0, -700.0, 30.0),
                P('route', 0.0, -1000.0, 30.0),
                P('route', 900.0, -1500.0, 30.0),
                P('dest', 1700.0, -1800.0, 30.0),
                P('attack', 600.0, -700.0, 40.0),
                P('attack', 1200.0, -1300.0, 40.0),
            },
        },
        {
            key = 'rescue_warehouse', name = 'Warehouse Rescue', type = 'rescue_fire', difficulty = 'veryhard',
            points = {
                P('start', 300.0, -900.0, 30.0),
                P('hostage', 500.0, -1400.0, 30.0),
                P('enemy', 480.0, -1360.0, 30.0),
                P('enemy', 540.0, -1440.0, 30.0),
                P('enemy', 430.0, -1470.0, 30.0),
                P('enemy', 560.0, -1320.0, 30.0),
                P('extract', 500.0, -500.0, 30.0),
            },
        },
        {
            key = 'survival_mirror', name = 'Mirror Park Survival', type = 'survival', difficulty = 'veryhard',
            points = {
                P('arena', 1000.0, -700.0, 57.0, { radius = 120.0 }),
                P('enemy', 1080.0, -640.0, 57.0),
                P('enemy', 920.0, -640.0, 57.0),
                P('enemy', 1080.0, -780.0, 57.0),
                P('enemy', 920.0, -780.0, 57.0),
                P('enemy', 1000.0, -580.0, 57.0),
            },
        },
        {
            key = 'koth_legion', name = 'King of Legion', type = 'koth', difficulty = 'veryhard',
            points = {
                P('zone', 215.0, -810.0, 30.0, { radius = 25.0 }),
                P('spawn_a', 180.0, -780.0, 30.0),
                P('spawn_b', 250.0, -840.0, 30.0),
            },
        },
        {
            key = 'marathon_city', name = 'City Marathon', type = 'marathon', difficulty = 'veryhard',
            points = {
                P('stage', 215.0, -810.0, 30.0, { mode = 'car' }),
                P('checkpoint', 700.0, -700.0, 28.0),
                P('checkpoint', 900.0, -1500.0, 25.0),
                P('stage', -1300.0, -1500.0, 4.0, { mode = 'bike' }),
                P('checkpoint', -1150.0, -1650.0, 5.0),
                P('checkpoint', -1000.0, -1500.0, 6.0),
                P('stage', 1000.0, -700.0, 57.0, { mode = 'foot' }),
                P('checkpoint', 1100.0, -600.0, 57.0),
                P('checkpoint', 900.0, -500.0, 57.0),
                P('finish', 215.0, -810.0, 30.0),
            },
        },
    }
end
