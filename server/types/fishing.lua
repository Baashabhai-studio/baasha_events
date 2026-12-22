-- FILE: server/types/fishing.lua
-- Baasha Studio — baasha_events — fishing contest: cast in a zone, win the timing minigame, the
-- server rolls the fish and the weight. Heaviest total wins.

local T = {}

---@param run table
---@param src number
local function sendZone(run, src)
    local p = Runs.Player(run, src)
    local zones = Runs.Points(run, 'zone')
    if not p or #zones == 0 then return end
    local zone = zones[((tonumber(p.zone) or 1) - 1) % #zones + 1]
    Runs.SetObjective(run, src, zone, { label = L('point.zone'), mode = 'default', radius = Config.Fishing.zoneRadius })
    Runs.SetGoal(run, src, L('hud.fish', { weight = ('%.1f'):format(tonumber(p.weight) or 0.0) }))
end

function T.start(run)
    local start = Runs.Points(run, 'start')[1]
    for index = 1, #run.order do
        local src = run.order[index]
        local p = Runs.Player(run, src)
        if p and start then
            local radians = math.rad(tonumber(start.heading) or 0.0)
            local rx, ry = math.cos(radians), math.sin(radians)
            Runs.Teleport(run, src, {
                x = start.x + rx * ((index - 1) * 2.0),
                y = start.y + ry * ((index - 1) * 2.0),
                z = start.z,
                heading = start.heading,
            })
            p.fish = 0
            p.weight = 0.0
            p.zone = math.random(1, math.max(1, #Runs.Points(run, 'zone')))
            p.progress = 0
            sendZone(run, src)
            TriggerClientEvent('baasha_events:client:giveRod', src, true)
        end
    end
end

--- The zone the player is standing in, or nil.
---@param run table
---@param coords vector3
---@return table|nil
local function zoneAt(run, coords)
    local zones = Runs.Points(run, 'zone')
    local radius = tonumber(Config.Fishing.zoneRadius) or 45.0
    for index = 1, #zones do
        if BE.Dist2D(coords, zones[index]) <= radius then return zones[index] end
    end
    return nil
end

function T.onAction(run, src, action, data)
    local p = Runs.Player(run, src)
    if not p then return end

    if action == 'cast' then
        if not Runs.Throttle(src, 'cast', 2500) then return end
        local coords = Bridge.Security.GetCoords(src)
        if type(coords) ~= 'vector3' and type(coords) ~= 'table' then return end
        local zone = zoneAt(run, coords)
        if not zone then
            Runs.Notify(src, L('hud.fish_cast'), 'warning')
            return
        end

        local quality = tonumber(data and data.quality) or 0.5
        quality = BE.Clamp(quality, 0.0, 1.0)

        local fish = BE.PickWeighted(Config.Fish) or Config.Fish[1]
        local spread = (tonumber(fish.maxKg) or 1.0) - (tonumber(fish.minKg) or 0.5)
        local weight = (tonumber(fish.minKg) or 0.5) + math.random() * spread
        weight = weight * (0.75 + quality * 0.6)
        if quality >= 0.92 then weight = weight * 1.15 end
        weight = BE.Round(weight, 2)

        p.fish = (tonumber(p.fish) or 0) + 1
        p.weight = BE.Round((tonumber(p.weight) or 0.0) + weight, 2)
        p.score = math.floor((tonumber(p.weight) or 0.0) * 100)
        p.progress = p.fish
        Progress.AddMetric(src, 'fish', 1)

        Runs.SetGoal(run, src, L('hud.fish', { weight = ('%.1f'):format(p.weight) }))
        Runs.Notify(src, L('minigame.caught', {
            fish = L('fish.' .. tostring(fish.id)),
            weight = ('%.2f'):format(weight),
        }), quality >= 0.92 and 'success' or 'info')
        Runs.HudNow(run)
    end
end

function T.tick(run)
    -- nothing per second
end

function T.finish(run)
    return Runs.ResultsBy(run, 'score')
end

EventTypes.SetHandler('fishing', T)
return T
