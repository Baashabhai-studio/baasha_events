-- FILE: config_types.lua
-- Baasha Studio — baasha_events — data used by the event types: builder point kinds, vehicle
-- lists, fish, NPC models, event weapons, rewards and the per-type extra settings.

Config.PointKinds = {
    start      = { label = 'point.start',      icon = 'fas fa-play',           colour = '#3ddc84' },
    grid       = { label = 'point.grid',       icon = 'fas fa-flag',           colour = '#3ddc84' },
    checkpoint = { label = 'point.checkpoint', icon = 'fas fa-map-marker-alt', colour = '#facc15' },
    finish     = { label = 'point.finish',     icon = 'fas fa-flag-checkered', colour = '#3ddc84' },
    depot      = { label = 'point.depot',      icon = 'fas fa-warehouse',      colour = '#facc15' },
    drop       = { label = 'point.drop',       icon = 'fas fa-box',            colour = '#facc15' },
    area       = { label = 'point.area',       icon = 'fas fa-circle',         colour = '#facc15' },
    treasure   = { label = 'point.treasure',   icon = 'fas fa-gem',            colour = '#facc15' },
    zone       = { label = 'point.zone',       icon = 'fas fa-water',          colour = '#facc15' },
    target     = { label = 'point.target',     icon = 'fas fa-camera',         colour = '#facc15' },
    ring       = { label = 'point.ring',       icon = 'fas fa-ring',           colour = '#facc15' },
    trailer    = { label = 'point.trailer',    icon = 'fas fa-truck',          colour = '#facc15' },
    npc        = { label = 'point.npc',        icon = 'fas fa-user-injured',   colour = '#ef4444' },
    hospital   = { label = 'point.hospital',   icon = 'fas fa-hospital',       colour = '#3ddc84' },
    vault      = { label = 'point.vault',      icon = 'fas fa-vault',          colour = '#ef4444' },
    loot       = { label = 'point.loot',       icon = 'fas fa-sack-dollar',    colour = '#facc15' },
    escape     = { label = 'point.escape',     icon = 'fas fa-car-side',       colour = '#3ddc84' },
    start_a    = { label = 'point.start_a',    icon = 'fas fa-users',          colour = '#3ddc84' },
    start_b    = { label = 'point.start_b',    icon = 'fas fa-users',          colour = '#ef4444' },
    route      = { label = 'point.route',      icon = 'fas fa-route',          colour = '#facc15' },
    dest       = { label = 'point.dest',       icon = 'fas fa-flag-checkered', colour = '#3ddc84' },
    attack     = { label = 'point.attack',     icon = 'fas fa-crosshairs',     colour = '#ef4444' },
    hostage    = { label = 'point.hostage',    icon = 'fas fa-user-shield',    colour = '#ef4444' },
    enemy      = { label = 'point.enemy',      icon = 'fas fa-skull',          colour = '#ef4444' },
    extract    = { label = 'point.extract',    icon = 'fas fa-helicopter',     colour = '#3ddc84' },
    arena      = { label = 'point.arena',      icon = 'fas fa-shield-alt',     colour = '#ef4444' },
    spawn_a    = { label = 'point.spawn_a',    icon = 'fas fa-users',          colour = '#3ddc84' },
    spawn_b    = { label = 'point.spawn_b',    icon = 'fas fa-users',          colour = '#ef4444' },
    stage      = { label = 'point.stage',      icon = 'fas fa-exchange-alt',   colour = '#facc15' },
}

Config.Difficulty = {
    normal   = { label = 'difficulty.normal',    score = 1, xp = 1.0 },
    hard     = { label = 'difficulty.hard',      score = 2, xp = 1.35 },
    veryhard = { label = 'difficulty.veryhard',  score = 3, xp = 1.8 },
}

-- ── vehicles ───────────────────────────────────────────────────────────────────────────────────
Config.Vehicles = {
    car_race = { 'sultan', 'elegy2', 'buffalo3', 'comet5', 'penumbra', 'jester', 'massacro' },
    offroad = { 'bf400', 'sanchez', 'bifta', 'trophytruck', 'kamacho', 'rebel', 'dune' },
    boat = { 'seashark', 'speeder', 'jetmax', 'squalo', 'toro', 'tropic' },
    bike = { 'bmx', 'scorcher', 'tribike', 'fixter', 'cruiser' },
    air_fixed = { 'dodo', 'stunt', 'luxor', 'mallard', 'cuban800' },
    air_heli = { 'maverick', 'frogger', 'swift', 'supervolito' },
    delivery = { 'speedo', 'boxville2', 'rumpo', 'burrito3' },
    trucking = { 'phantom', 'packer', 'hauler' },
    convoy = { 'stockade' },
    marathon = { car = 'sultan', bike = 'bmx', boat = 'seashark', foot = nil },
}

Config.Trucks = {
    trailer = 'trailers2',
    trailerAlt = 'trailers',
}

-- ── fishing ───────────────────────────────────────────────────────────────────────────────────
Config.Fish = {
    { id = 'mackerel', minKg = 0.4, maxKg = 1.8, chance = 26 },
    { id = 'bream',    minKg = 0.7, maxKg = 3.2, chance = 20 },
    { id = 'salmon',   minKg = 1.2, maxKg = 5.5, chance = 16 },
    { id = 'trout',    minKg = 0.9, maxKg = 4.0, chance = 14 },
    { id = 'cod',      minKg = 1.5, maxKg = 7.0, chance = 11 },
    { id = 'tuna',     minKg = 6.0, maxKg = 24.0, chance = 7 },
    { id = 'marlin',   minKg = 15.0, maxKg = 60.0, chance = 4 },
    { id = 'tycoon',   minKg = 30.0, maxKg = 90.0, chance = 2 },
}

Config.Fishing = {
    castMs = 2200,
    minigameMs = 2600,
    perfectMs = 520,          -- a hit inside this window is perfect and weighs more
    biteDelayMin = 900,
    biteDelayMax = 2600,
    zoneRadius = 45.0,
}

-- ── npcs and event weapons ────────────────────────────────────────────────────────────────────
Config.NPCs = {
    enemies = {
        { model = 'g_m_y_lost_01',   weapons = { 'WEAPON_PISTOL', 'WEAPON_MICROSMG' } },
        { model = 'g_m_y_lost_02',   weapons = { 'WEAPON_PISTOL', 'WEAPON_SMG' } },
        { model = 'g_m_y_ballaeast_01', weapons = { 'WEAPON_PISTOL', 'WEAPON_PUMPSHOTGUN' } },
        { model = 'g_m_y_mexgoon_01', weapons = { 'WEAPON_PISTOL', 'WEAPON_COMPACTRIFLE' } },
        { model = 'g_m_y_salvaboss_01', weapons = { 'WEAPON_PISTOL50', 'WEAPON_SMG' } },
        { model = 'g_m_importexport_01', weapons = { 'WEAPON_PISTOL', 'WEAPON_CARBINERIFLE' } },
    },
    hostage = { models = { 'a_m_y_business_01', 'a_f_y_business_01', 'a_m_m_business_01' } },
    hurt = { models = { 'a_m_y_business_01', 'a_f_y_business_02', 'a_m_m_hasjew_01' } },
    difficulty = {
        normal   = { health = 160, armour = 0,  accuracy = 20, armourWeapon = 1 },
        hard     = { health = 220, armour = 40, accuracy = 30, armourWeapon = 2 },
        veryhard = { health = 280, armour = 60, accuracy = 38, armourWeapon = 3 },
    },
}

Config.EventWeapons = {
    heist = {
        a = { 'WEAPON_PISTOL', 'WEAPON_MICROSMG' },
        b = { 'WEAPON_PISTOL50', 'WEAPON_CARBINERIFLE' },
    },
    convoy = {
        a = { 'WEAPON_PISTOL', 'WEAPON_SMG' },
        b = { 'WEAPON_PISTOL', 'WEAPON_COMPACTRIFLE' },
    },
    rescue_fire = { { 'WEAPON_PISTOL', 'WEAPON_SMG', 'WEAPON_PUMPSHOTGUN' } },
    survival = { { 'WEAPON_PISTOL', 'WEAPON_SMG', 'WEAPON_PUMPSHOTGUN' } },
    koth = { { 'WEAPON_PISTOL', 'WEAPON_SMG', 'WEAPON_COMPACTRIFLE' } },
}

Config.Weapons = {
    ammo = 250,
    meleeBlocked = true,
}

-- ── rewards by difficulty ────────────────────────────────────────────────────────────────────
Config.Rewards = {
    normal = {
        [1] = { { type = 'money', account = 'bank', amount = 5000 }, { type = 'xp', amount = 120 } },
        [2] = { { type = 'money', account = 'bank', amount = 2500 }, { type = 'xp', amount = 80 } },
        [3] = { { type = 'money', account = 'bank', amount = 1500 }, { type = 'xp', amount = 60 } },
        finished = { { type = 'money', account = 'bank', amount = 750 }, { type = 'xp', amount = 35 } },
    },
    hard = {
        [1] = { { type = 'money', account = 'bank', amount = 9000 }, { type = 'xp', amount = 200 } },
        [2] = { { type = 'money', account = 'bank', amount = 4500 }, { type = 'xp', amount = 130 } },
        [3] = { { type = 'money', account = 'bank', amount = 2500 }, { type = 'xp', amount = 100 } },
        finished = { { type = 'money', account = 'bank', amount = 1200 }, { type = 'xp', amount = 60 } },
    },
    veryhard = {
        [1] = { { type = 'money', account = 'bank', amount = 18000 }, { type = 'xp', amount = 350 } },
        [2] = { { type = 'money', account = 'bank', amount = 9000 }, { type = 'xp', amount = 220 } },
        [3] = { { type = 'money', account = 'bank', amount = 5000 }, { type = 'xp', amount = 170 } },
        finished = { { type = 'money', account = 'bank', amount = 2500 }, { type = 'xp', amount = 100 } },
    },
}

-- ── gameplay tuning ───────────────────────────────────────────────────────────────────────────
Config.Treasure = {
    hintRadius = 140.0,          -- the first hint circle
    hintShrinkEvery = 60,        -- seconds between two shrinks
    hintShrinkBy = 22.0,
    hintMinRadius = 22.0,
    digMs = 3500,
    maxPerPlayer = 4,            -- how many treasures one player may dig up
}

Config.Photo = {
    maxDistance = 25.0,
    maxAngle = 35.0,
    cooldownMs = 1200,
}

Config.Trucking = {
    trailerHealth = 1000.0,
    healthWeight = 0.4,          -- part of the score that comes from the trailer health
}

Config.Koth = {
    scorePerSecond = 1,
    targetScore = 300,
    zoneRadius = 25.0,
}

Config.Survival = {
    waves = 5,
    waveGap = 12,                -- seconds between waves
    enemiesBase = 4,             -- enemies in wave 1, plus one per wave
}

Config.SaveNPC = {
    carryMs = 1500,
    unloadDistance = 6.0,
    hospitalRadius = 12.0,
}
