-- FILE: shared/types.lua
-- Baasha Studio — baasha_events — the event type registry, shared by both sides.
-- Each type is one file in server/types/ and one in client/types/ with the same id.

EventTypes = {
    order = {},
    defs = {},
    handlers = {},
    clientHandlers = {},
}

--- Register an event type (only the first registration of an id wins).
---@param id string
---@param def table
function EventTypes.Register(id, def)
    if type(id) ~= 'string' or id == '' then return end
    if EventTypes.defs[id] then return end
    def.id = id
    def.points = type(def.points) == 'table' and def.points or {}
    def.areas = type(def.areas) == 'table' and def.areas or {}
    def.limits = type(def.limits) == 'table' and def.limits or {}
    def.defaults = type(def.defaults) == 'table' and def.defaults or {}
    def.difficulty = def.difficulty or 'normal'
    def.icon = def.icon or 'fas fa-flag'
    def.combat = def.combat == true
    def.label = def.label or id
    EventTypes.defs[id] = def
    EventTypes.order[#EventTypes.order + 1] = id
end

---@param id string
---@return table|nil
function EventTypes.Get(id)
    return EventTypes.defs[id]
end

--- Every type id, in registration order (normal, hard, very hard).
---@return table
function EventTypes.All()
    local out = {}
    for index = 1, #EventTypes.order do
        out[#out + 1] = EventTypes.defs[EventTypes.order[index]]
    end
    return out
end

--- The per-type defaults merged over the hard defaults.
---@param id string
---@return table
function EventTypes.Settings(id)
    local def = EventTypes.defs[id]
    local settings = {
        minPlayers = 2,
        maxPlayers = 16,
        timeLimit = 600,
        teams = false,
        teamSize = 0,
        laps = 1,
        vehicle = nil,
        vehicles = nil,
        xp = nil,
        allowedJobs = {},
        blockedJobs = {},
        allowDutyServices = false,
        minOnline = Config.MinOnlineToRun or 2,
    }
    if def and type(def.defaults) == 'table' then
        for key, value in pairs(def.defaults) do settings[key] = value end
    end
    return settings
end

--- The point count rule of one kind of a type: min, max.
---@param typeId string
---@param kind string
---@return number, number
function EventTypes.LimitOf(typeId, kind)
    local def = EventTypes.defs[typeId]
    local limits = def and def.limits or {}
    local rule = limits[kind]
    if type(rule) == 'table' then
        return tonumber(rule[1]) or 1, tonumber(rule[2]) or 1
    end
    return 1, 1
end

--- True when the kind is a search area (it carries a radius).
---@param typeId string
---@param kind string
---@return boolean
function EventTypes.IsArea(typeId, kind)
    local def = EventTypes.defs[typeId]
    if not def then return false end
    for index = 1, #def.areas do
        if def.areas[index] == kind then return true end
    end
    return false
end

--- How many points of a kind a point list holds.
---@param points table
---@param kind string
---@return number
function EventTypes.CountKind(points, kind)
    local total = 0
    if type(points) ~= 'table' then return 0 end
    for index = 1, #points do
        if type(points[index]) == 'table' and points[index].kind == kind then total = total + 1 end
    end
    return total
end

--- Check a point list against the type's rules.
---@param typeId string
---@param points table
---@return boolean, string|nil, table
function EventTypes.ValidatePoints(typeId, points)
    local def = EventTypes.defs[typeId]
    if not def then return false, 'unknown_type', {} end
    if type(points) ~= 'table' or #points == 0 then return false, 'no_points', {} end

    local counts = {}
    for index = 1, #points do
        local point = points[index]
        if type(point) ~= 'table' or not BE.ValidCoords(point) then return false, 'bad_point', counts end
        local kind = tostring(point.kind or '')
        if kind == '' then return false, 'bad_kind', counts end
        counts[kind] = (counts[kind] or 0) + 1
    end

    for index = 1, #def.points do
        local kind = def.points[index]
        local minCount, maxCount = EventTypes.LimitOf(typeId, kind)
        local have = counts[kind] or 0
        if have < minCount then return false, ('need_%s'):format(kind), counts end
        if have > maxCount then return false, ('too_many_%s'):format(kind), counts end
    end

    local known = {}
    for index = 1, #def.points do known[def.points[index]] = true end
    for kind, count in pairs(counts) do
        if not known[kind] and count > 0 then return false, ('unknown_kind_%s'):format(kind), counts end
    end

    return true, nil, counts
end

--- The ordered points of one kind.
---@param points table
---@param kind string
---@return table
function EventTypes.OfKind(points, kind)
    local out = {}
    if type(points) ~= 'table' then return out end
    for index = 1, #points do
        local point = points[index]
        if type(point) == 'table' and point.kind == kind then out[#out + 1] = point end
    end
    return out
end

---@param id string
---@param handler table
function EventTypes.SetHandler(id, handler)
    if type(id) == 'string' and type(handler) == 'table' then
        EventTypes.handlers[id] = handler
    end
end

---@param id string
---@return table|nil
function EventTypes.Handler(id)
    return EventTypes.handlers[id]
end

---@param id string
---@param handler table
function EventTypes.SetClientHandler(id, handler)
    if type(id) == 'string' and type(handler) == 'table' then
        EventTypes.clientHandlers[id] = handler
    end
end

---@param id string
---@return table|nil
function EventTypes.ClientHandler(id)
    return EventTypes.clientHandlers[id]
end

-- ════════════════════════════════════════════════════════════════════════════
-- THE 18 TYPES
-- ════════════════════════════════════════════════════════════════════════════

EventTypes.Register('delivery', {
    label = 'type.delivery.label', difficulty = 'normal', icon = 'fas fa-box-open', combat = false,
    points = { 'start', 'depot', 'drop' }, areas = {},
    limits = { drop = { 5, 20 } },
    defaults = { minPlayers = 1, maxPlayers = 20, timeLimit = 600, vehicle = 'speedo' },
})

EventTypes.Register('hiking', {
    label = 'type.hiking.label', difficulty = 'normal', icon = 'fas fa-hiking', combat = false,
    points = { 'start', 'checkpoint', 'finish' }, areas = {},
    limits = { checkpoint = { 2, 20 } },
    defaults = { minPlayers = 2, maxPlayers = 20, timeLimit = 900 },
})

EventTypes.Register('cycle_race', {
    label = 'type.cycle_race.label', difficulty = 'normal', icon = 'fas fa-bicycle', combat = false,
    points = { 'grid', 'checkpoint', 'finish' }, areas = {},
    limits = { checkpoint = { 2, 30 } },
    defaults = { minPlayers = 2, maxPlayers = 12, timeLimit = 600, vehicle = 'bmx' },
})

EventTypes.Register('treasure', {
    label = 'type.treasure.label', difficulty = 'normal', icon = 'fas fa-gem', combat = false,
    points = { 'start', 'area', 'treasure' }, areas = { 'area' },
    limits = { treasure = { 5, 30 } },
    defaults = { minPlayers = 1, maxPlayers = 20, timeLimit = 600, treasures = 5 },
})

EventTypes.Register('fishing', {
    label = 'type.fishing.label', difficulty = 'normal', icon = 'fas fa-fish', combat = false,
    points = { 'start', 'zone' }, areas = {},
    limits = { zone = { 1, 6 } },
    defaults = { minPlayers = 1, maxPlayers = 20, timeLimit = 900 },
})

EventTypes.Register('photo_hunt', {
    label = 'type.photo_hunt.label', difficulty = 'normal', icon = 'fas fa-camera', combat = false,
    points = { 'start', 'target' }, areas = {},
    limits = { target = { 5, 20 } },
    defaults = { minPlayers = 1, maxPlayers = 20, timeLimit = 600 },
})

EventTypes.Register('car_race', {
    label = 'type.car_race.label', difficulty = 'hard', icon = 'fas fa-flag-checkered', combat = false,
    points = { 'grid', 'checkpoint', 'finish' }, areas = {},
    limits = { checkpoint = { 2, 30 } },
    defaults = { minPlayers = 2, maxPlayers = 16, timeLimit = 600, laps = 1, vehicle = 'sultan' },
})

EventTypes.Register('offroad_race', {
    label = 'type.offroad_race.label', difficulty = 'hard', icon = 'fas fa-truck-monster', combat = false,
    points = { 'grid', 'checkpoint', 'finish' }, areas = {},
    limits = { checkpoint = { 2, 30 } },
    defaults = { minPlayers = 2, maxPlayers = 16, timeLimit = 900, laps = 1, vehicle = 'bifta' },
})

EventTypes.Register('boat_race', {
    label = 'type.boat_race.label', difficulty = 'hard', icon = 'fas fa-ship', combat = false,
    points = { 'grid', 'checkpoint', 'finish' }, areas = {},
    limits = { checkpoint = { 2, 30 } },
    defaults = { minPlayers = 2, maxPlayers = 12, timeLimit = 900, laps = 1, vehicle = 'seashark' },
})

EventTypes.Register('air_race', {
    label = 'type.air_race.label', difficulty = 'hard', icon = 'fas fa-plane', combat = false,
    points = { 'grid', 'ring', 'finish' }, areas = {},
    limits = { ring = { 2, 30 } },
    defaults = { minPlayers = 1, maxPlayers = 8, timeLimit = 900, vehicle = 'dodo' },
})

EventTypes.Register('trucking', {
    label = 'type.trucking.label', difficulty = 'hard', icon = 'fas fa-truck', combat = false,
    points = { 'start', 'trailer', 'drop' }, areas = {},
    limits = { drop = { 1, 3 } },
    defaults = { minPlayers = 1, maxPlayers = 12, timeLimit = 900, vehicle = 'phantom' },
})

EventTypes.Register('save_npc', {
    label = 'type.save_npc.label', difficulty = 'hard', icon = 'fas fa-user-injured', combat = false,
    points = { 'start', 'area', 'npc', 'hospital' }, areas = { 'area' },
    limits = { npc = { 3, 10 } },
    defaults = { minPlayers = 2, maxPlayers = 16, timeLimit = 900, teams = true, teamSize = 4 },
})

EventTypes.Register('heist', {
    label = 'type.heist.label', difficulty = 'veryhard', icon = 'fas fa-mask', combat = true,
    points = { 'start_a', 'start_b', 'vault', 'loot', 'escape' }, areas = {},
    limits = { loot = { 2, 4 } },
    defaults = { minPlayers = 4, maxPlayers = 16, timeLimit = 900, teams = true, teamSize = 8 },
})

EventTypes.Register('convoy', {
    label = 'type.convoy.label', difficulty = 'veryhard', icon = 'fas fa-truck-monster', combat = true,
    points = { 'start', 'route', 'dest', 'attack' }, areas = {},
    limits = { route = { 2, 12 }, attack = { 1, 6 } },
    defaults = { minPlayers = 4, maxPlayers = 16, timeLimit = 900, teams = true, teamSize = 8, vehicle = 'stockade' },
})

EventTypes.Register('rescue_fire', {
    label = 'type.rescue_fire.label', difficulty = 'veryhard', icon = 'fas fa-fire-extinguisher', combat = true,
    points = { 'start', 'hostage', 'enemy', 'extract' }, areas = {},
    limits = { enemy = { 4, 12 } },
    defaults = { minPlayers = 2, maxPlayers = 8, timeLimit = 900 },
})

EventTypes.Register('survival', {
    label = 'type.survival.label', difficulty = 'veryhard', icon = 'fas fa-skull', combat = true,
    points = { 'arena', 'enemy' }, areas = { 'arena' },
    limits = { enemy = { 4, 12 } },
    defaults = { minPlayers = 1, maxPlayers = 8, timeLimit = 1200 },
})

EventTypes.Register('koth', {
    label = 'type.koth.label', difficulty = 'veryhard', icon = 'fas fa-chess-rook', combat = true,
    points = { 'zone', 'spawn_a', 'spawn_b' }, areas = { 'zone' },
    defaults = { minPlayers = 4, maxPlayers = 16, timeLimit = 900, teams = true, teamSize = 8 },
})

EventTypes.Register('marathon', {
    label = 'type.marathon.label', difficulty = 'veryhard', icon = 'fas fa-running', combat = false,
    points = { 'stage', 'checkpoint', 'finish' }, areas = {},
    limits = { stage = { 3, 6 }, checkpoint = { 3, 30 } },
    defaults = { minPlayers = 2, maxPlayers = 16, timeLimit = 1800 },
})
