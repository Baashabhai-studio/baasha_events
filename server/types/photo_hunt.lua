-- FILE: server/types/photo_hunt.lua
-- Baasha Studio — baasha_events — photo hunt: find the places from the clues, aim the camera at
-- the target (the client checks the angle) and press E. Most photos wins.

local T = {}

---@param run table
---@param src number
local function sendNext(run, src)
    local p = Runs.Player(run, src)
    if not p then return end
    local targets = Runs.Points(run, 'target')
    for index = 1, #targets do
        if not p.taken[index] then
            Runs.SetObjective(run, src, targets[index], {
                label = L('point.target'), index = index, total = #targets, mode = 'default',
                radius = 60.0,
            })
            Runs.SetGoal(run, src, L('hud.photos', { count = tonumber(p.photos) or 0 }))
            return
        end
    end
    -- everything taken: wait for the clock, the run is already won
    Runs.ClearObjective(src)
    Runs.Finished(run, src, { silent = true, goal = L('results.finished') })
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
                x = start.x + rx * ((index - 1) * 1.6),
                y = start.y + ry * ((index - 1) * 1.6),
                z = start.z,
                heading = start.heading,
            })
            p.photos = 0
            p.taken = {}
            p.progress = 0
            sendNext(run, src)
        end
    end
end

function T.onAction(run, src, action, data)
    local p = Runs.Player(run, src)
    if not p then return end
    if action == 'photo' then
        if not Runs.Throttle(src, 'photo', tonumber(Config.Photo.cooldownMs) or 1200) then return end
        local index = math.floor(tonumber(data and data.index) or 0)
        local targets = Runs.Points(run, 'target')
        local target = targets[index]
        if not target then return end
        if p.taken[index] then return end
        if not Runs.Check(run, src, target, {
            distance = tonumber(Config.Photo.maxDistance) or 25.0, speed = 'foot', mode = 'default',
        }) then
            return
        end

        p.taken[index] = true
        p.photos = (tonumber(p.photos) or 0) + 1
        p.score = p.photos
        p.progress = p.photos
        Progress.AddMetric(src, 'photos', 1)
        Runs.Notify(src, L('hud.photos', { count = p.photos }), 'success')
        sendNext(run, src)

        local done = true
        for other in pairs(run.players) do
            local op = Runs.Player(run, other)
            if op and not op.finished then done = false break end
        end
        if done then
            for other in pairs(run.players) do Runs.Finished(run, other, { silent = true }) end
            Runs.Finish(run, 'finished')
        end
    end
end

function T.tick(run)
    -- nothing per second
end

function T.finish(run)
    return Runs.ResultsBy(run, 'score')
end

EventTypes.SetHandler('photo_hunt', T)
return T
