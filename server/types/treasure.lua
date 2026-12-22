-- FILE: server/types/treasure.lua
-- Baasha Studio — baasha_events — treasure hunt: a search area, a hint circle that shrinks every
-- minute and 3 to 8 treasures hidden at random spots. The server knows where they are.

local T = {}

---@param run table
---@return table|nil
local function areaPoint(run)
    return Runs.Points(run, 'area')[1] or Runs.Points(run, 'start')[1]
end

---@param run table
---@param src number
local function sendHint(run, src)
    local p = Runs.Player(run, src)
    local area = areaPoint(run)
    if not p or not area then return end
    Runs.SetObjective(run, src, {
        x = area.x, y = area.y, z = area.z,
        radius = tonumber(run.hintRadius) or Config.Treasure.hintRadius,
        kind = 'area',
    }, { label = L('point.area'), mode = 'default', showBlip = true })
    Runs.SetGoal(run, src, L('hud.treasures', { count = tonumber(p.treasures) or 0 }))
end

function T.start(run)
    local start = Runs.Points(run, 'start')[1] or areaPoint(run)
    local spots = Runs.Points(run, 'treasure')
    local hiddenCount = math.max(3, math.min(8, math.ceil(#spots / 3)))
    run.hidden = {}
    run.hintRadius = tonumber(Config.Treasure.hintRadius) or 140.0
    run.hintTimer = os.time()

    local pool = {}
    for index = 1, #spots do pool[index] = index end
    BE.Shuffle(pool)
    for index = 1, math.min(hiddenCount, #pool) do
        run.hidden[pool[index]] = { point = spots[pool[index]], found = false }
    end

    for index = 1, #run.order do
        local src = run.order[index]
        local p = Runs.Player(run, src)
        if p and start then
            local radians = math.rad(tonumber(start.heading) or 0.0)
            local rx, ry = math.cos(radians), math.sin(radians)
            Runs.Teleport(run, src, {
                x = start.x + rx * ((index - 1) * 1.5),
                y = start.y + ry * ((index - 1) * 1.5),
                z = start.z,
                heading = start.heading,
            })
            p.treasures = 0
            p.progress = 0
            sendHint(run, src)
        end
    end
end

--- The nearest treasure that is still hidden, or nil.
---@param run table
---@param coords vector3|table
---@return number|nil index
local function nearestHidden(run, coords)
    local best, bestDistance = nil, 6.0
    for index, entry in pairs(run.hidden or {}) do
        if not entry.found then
            local distance = BE.Dist(coords, entry.point)
            if distance <= bestDistance then
                best, bestDistance = index, distance
            end
        end
    end
    return best
end

function T.onAction(run, src, action, data)
    local p = Runs.Player(run, src)
    if not p then return end

    if action == 'dig' then
        if not Runs.Throttle(src, 'dig', 1200) then return end
        local area = areaPoint(run)
        local coords = Bridge.Security.GetCoords(src)
        if not area or type(coords) ~= 'vector3' and type(coords) ~= 'table' then return end

        local radius = tonumber(area.radius) or 250.0
        if BE.Dist2D(coords, area) > radius then
            Runs.Notify(src, L('errors.too_far'), 'error')
            return
        end

        local index = nearestHidden(run, coords)
        if not index then
            Runs.Notify(src, L('minigame.miss'), 'warning')
            -- every wrong dig tightens the hint a little
            run.hintRadius = math.max(tonumber(Config.Treasure.hintMinRadius) or 22.0,
                (tonumber(run.hintRadius) or 140.0) - 6.0)
            sendHint(run, src)
            return
        end

        run.hidden[index].found = true
        p.treasures = (tonumber(p.treasures) or 0) + 1
        p.score = p.treasures
        p.progress = p.treasures
        Runs.SetGoal(run, src, L('hud.treasures', { count = p.treasures }))
        Progress.AddMetric(src, 'treasures', 1)
        Runs.Notify(src, L('hud.treasures', { count = p.treasures }), 'success')

        local left = 0
        for _, entry in pairs(run.hidden) do
            if not entry.found then left = left + 1 end
        end
        if left == 0 then
            for other in pairs(run.players) do Runs.Finished(run, other, { silent = true }) end
            Runs.Finish(run, 'finished')
        else
            sendHint(run, src)
        end
    end
end

function T.tick(run, left)
    local shrinkEvery = tonumber(Config.Treasure.hintShrinkEvery) or 60
    if os.time() - (tonumber(run.hintTimer) or 0) >= shrinkEvery then
        run.hintTimer = os.time()
        run.hintRadius = math.max(tonumber(Config.Treasure.hintMinRadius) or 22.0,
            (tonumber(run.hintRadius) or 140.0) - (tonumber(Config.Treasure.hintShrinkBy) or 22.0))
        for src in pairs(run.players) do sendHint(run, src) end
    end
end

function T.finish(run)
    return Runs.ResultsBy(run, 'score')
end

EventTypes.SetHandler('treasure', T)
return T
