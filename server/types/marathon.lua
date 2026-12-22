-- FILE: server/types/marathon.lua
-- Baasha Studio — baasha_events — marathon: 3 to 6 stages of car, bike, foot or boat checkpoints.
-- The vehicle changes at every stage start, the total time wins.

local T = {}

local VEHICLE_POOL = {
    car = { 'sultan', 'elegy2', 'buffalo3', 'comet5' },
    bike = { 'bmx', 'scorcher', 'tribike' },
    boat = { 'seashark', 'speeder', 'jetmax' },
}

---@param run table
local function buildStages(run)
    run.stages = {}
    run.finishPoint = Runs.Points(run, 'finish')[1]
    local current = nil
    for index = 1, #run.points do
        local point = run.points[index]
        if point.kind == 'stage' then
            current = { point = point, checkpoints = {}, mode = tostring(point.mode or 'car') }
            run.stages[#run.stages + 1] = current
        elseif point.kind == 'checkpoint' and current then
            current.checkpoints[#current.checkpoints + 1] = point
        end
    end
end

---@param run table
---@param mode string
---@return string|nil
local function modelOf(run, mode)
    if mode == 'foot' then return nil end
    if type(run.settings.vehicle) == 'string' and run.settings.vehicle ~= '' then return run.settings.vehicle end
    local pool = VEHICLE_POOL[mode] or VEHICLE_POOL.car
    return pool[math.random(1, #pool)]
end

--- Put a player on a stage: new vehicle, teleport, first checkpoint of the stage.
---@param run table
---@param src number
---@param stageIndex number
local function enterStage(run, src, stageIndex)
    local stage = run.stages[stageIndex]
    local p = Runs.Player(run, src)
    if not stage or not p then return end

    if p.vehicle and p.vehicle ~= 0 and DoesEntityExist(p.vehicle) then
        DeleteEntity(p.vehicle)
    end
    p.vehicle = nil
    p.stage = stageIndex
    p.cp = 1

    local point = stage.point
    local model = modelOf(run, stage.mode)
    if model then
        local vehicle = Runs.SpawnVehicle(run, model, point, { heading = point.heading, plate = 'EVENT', water = stage.mode == 'boat' })
        if vehicle ~= 0 then
            Runs.Teleport(run, src, point, { vehicle = vehicle, seat = -1 })
            p.vehicle = vehicle
            if Bridge.Keys.IsSupported() then
                Bridge.Keys.GiveKeys(src, GetVehicleNumberPlateText(vehicle))
            end
        else
            Runs.Teleport(run, src, point)
        end
    else
        Runs.Teleport(run, src, point)
    end

    local target = stage.checkpoints[1] or run.finishPoint
    Runs.SetObjective(run, src, target, {
        index = 1, total = #stage.checkpoints, mode = stage.mode,
    })
    Runs.SetGoal(run, src, L('hud.stage', { current = stageIndex, total = #run.stages }))
end

function T.start(run)
    buildStages(run)
    run.raceMode = run.stages[1] and run.stages[1].mode or 'car'
    for index = 1, #run.order do
        local src = run.order[index]
        local p = Runs.Player(run, src)
        if p then
            p.progress = 0
            p.stage = 1
            p.cp = 1
            p.finished = false
            enterStage(run, src, 1)
        end
    end
end

function T.onAction(run, src, action, data)
    local p = Runs.Player(run, src)
    if not p or p.finished then return end
    if action ~= 'checkpoint' then return end

    local stage = run.stages[tonumber(p.stage) or 1]
    if not stage then return end
    local target = stage.checkpoints[tonumber(p.cp) or 1]
    local isFinish = false
    if not target then
        target = run.finishPoint
        isFinish = true
    end
    if not target then return end

    local speed = stage.mode == 'foot' and 'foot' or (stage.mode == 'bike' and 'bike' or (stage.mode == 'boat'
        and 'boat' or 'car'))
    local mode = stage.mode == 'foot' and 'default' or 'vehicle'
    local ok = Runs.Check(run, src, target, { speed = speed, mode = mode })
    if not ok then return end

    if isFinish then
        Runs.Finished(run, src, { message = L('results.finished') })
        local allDone = true
        for _, other in pairs(run.players) do
            if not other.finished then allDone = false break end
        end
        if allDone then Runs.Finish(run, 'finished') end
        return
    end

    p.cp = (tonumber(p.cp) or 1) + 1
    p.progress = ((tonumber(p.stage) or 1) - 1) * 10 + p.cp
    local nextTarget = stage.checkpoints[p.cp]
    if nextTarget then
        Runs.SetObjective(run, src, nextTarget, {
            index = p.cp, total = #stage.checkpoints, mode = stage.mode,
        })
        Runs.SetGoal(run, src, L('hud.stage', { current = p.stage, total = #run.stages }) .. '  ·  '
            .. L('hud.checkpoint', { current = p.cp, total = #stage.checkpoints }))
        return
    end

    -- stage done: move to the next stage start (or the finish line)
    local nextStage = run.stages[(tonumber(p.stage) or 1) + 1]
    if nextStage then
        Runs.Notify(src, L('hud.stage', { current = p.stage + 1, total = #run.stages }), 'info')
        enterStage(run, src, p.stage + 1)
    else
        Runs.SetObjective(run, src, run.finishPoint, { index = 1, total = 1, mode = stage.mode })
        Runs.SetGoal(run, src, L('hud.checkpoint', { current = 1, total = 1 }))
    end
end

function T.tick(run)
    -- nothing per second
end

function T.finish(run)
    return Runs.ResultsBy(run, 'time')
end

EventTypes.SetHandler('marathon', T)
return T
