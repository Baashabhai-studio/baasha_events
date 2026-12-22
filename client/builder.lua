-- FILE: client/builder.lua
-- Baasha Studio — baasha_events — the in-world event builder. Aim, place every point the type needs,
-- save it in the NUI form. Controls are the same feel as the restaurant placement tool.

Builder = {
    active = false,
    typeId = nil,
    def = nil,
    points = {},
    kinds = {},
    selected = 1,
    heading = 0.0,
    height = 0.0,
    radius = 40.0,
    stageMode = 'car',
    pending = nil,
    markerThread = nil,
}

local RAY_DIST = 200.0
local RAY_FLAGS = 17
local RAY_FLAGS_OBJECTS = 16

local BLOCKED_CONTROLS = {
    14, 15, 16, 17,          -- weapon wheel / next-prev weapon
    24, 25,                  -- attack
    37,                      -- select weapon
    140, 141, 142,           -- melee
    44, 45, 10, 11,          -- Q / R / PageUp / PageDown (read and blocked)
    38, 48,                  -- E / Z
    39, 40,                  -- [ / ]
    191, 200, 202,           -- Enter, Esc, Backspace
    241, 242,                -- mouse wheel
}

local CANCEL_CONTROLS = { 200, 202 }

-- ════════════════════════════════════════════════════════════════════════════
-- SMALL HELPERS
-- ════════════════════════════════════════════════════════════════════════════

local function pressed(control)
    if IsDisabledControlJustPressed(0, control) then return true end
    return IsControlJustPressed(0, control)
end

local function down(control)
    if IsControlPressed(0, control) then return true end
    return IsDisabledControlPressed(0, control) and true or false
end

local function step()
    if down(21) then return 0.1 end        -- Shift: fine
    if down(36) then return 2.5 end        -- Ctrl: big
    return 0.5
end

local function rotationToDirection(rotation)
    local rx = math.rad(tonumber(rotation.x) or 0.0)
    local rz = math.rad(tonumber(rotation.z) or 0.0)
    local cosX = math.cos(rx)
    return { x = -math.sin(rz) * cosX, y = math.cos(rz) * cosX, z = math.sin(rx) }
end

--- Raycast from the gameplay camera, max 200 m.
---@return table|nil
local function cameraRay()
    local origin = GetGameplayCamCoord()
    local direction = rotationToDirection(GetGameplayCamRot(2))
    local targetX = origin.x + direction.x * RAY_DIST
    local targetY = origin.y + direction.y * RAY_DIST
    local targetZ = origin.z + direction.z * RAY_DIST
    local handle = StartShapeTestRay(origin.x, origin.y, origin.z, targetX, targetY, targetZ,
        RAY_FLAGS, PlayerPedId(), 0)
    local _, hit, coords = GetShapeTestResult(handle)
    if hit ~= 1 or not coords then return nil end
    return { x = coords.x + 0.0, y = coords.y + 0.0, z = coords.z + 0.0 }
end

-- ════════════════════════════════════════════════════════════════════════════
-- POINT KINDS
-- ════════════════════════════════════════════════════════════════════════════

--- Rebuild the kind list of the current type (label, icon, min, max, count).
function Builder.RefreshKinds()
    local typeDef = EventTypes.Get(tostring(Builder.typeId))
    Builder.kinds = {}
    if not typeDef then return end
    local counts = {}
    for index = 1, #Builder.points do
        local kind = Builder.points[index].kind
        counts[kind] = (counts[kind] or 0) + 1
    end
    for index = 1, #typeDef.points do
        local kind = typeDef.points[index]
        local minCount, maxCount = EventTypes.LimitOf(typeDef.id, kind)
        local info = (Config.PointKinds or {})[kind] or {}
        Builder.kinds[#Builder.kinds + 1] = {
            kind = kind,
            label = L(tostring(info.label or ('point.' .. kind))),
            icon = info.icon,
            min = minCount,
            max = maxCount,
            count = counts[kind] or 0,
            area = EventTypes.IsArea(typeDef.id, kind),
        }
    end
    if Builder.selected > #Builder.kinds then Builder.selected = 1 end
end

---@return table|nil
local function selectedKind()
    return Builder.kinds[Builder.selected]
end

--- Send the side card to the NUI.
function Builder.PushCard()
    local typeDef = EventTypes.Get(tostring(Builder.typeId))
    Client.Send('builder', {
        active = Builder.active,
        typeLabel = typeDef and L(typeDef.label) or '',
        kinds = Builder.kinds,
        selected = Builder.selected,
        total = #Builder.points,
        stageMode = Builder.stageMode,
    })
end

-- ════════════════════════════════════════════════════════════════════════════
-- DRAWING
-- ════════════════════════════════════════════════════════════════════════════

local function draw3d(x, y, z, text, scale, r, g, b)
    SetTextScale(scale, scale)
    SetTextFont(4)
    SetTextColour(r, g, b, 235)
    SetTextCentre(true)
    SetTextOutline()
    BeginTextCommandDisplayText('STRING')
    AddTextComponentSubstringPlayerName(text)
    SetDrawOrigin(x, y, z, 0)
    EndTextCommandDisplayText(0.0, 0.0)
    ClearDrawOrigin()
end

local function drawMarkerSet(point, index, isSelected)
    local info = (Config.PointKinds or {})[point.kind] or {}
    local r, g, b = BE.HexToRgb(info.colour, 250, 204, 21)
    local alpha = isSelected and 170 or 90
    DrawMarker(1, point.x, point.y, point.z - 0.95, 0, 0, 0, 0, 0, 0,
        1.6, 1.6, 1.0, r, g, b, alpha, false, false, 2, false, nil, nil, false)
    DrawMarker(20, point.x, point.y, point.z + 1.1, 0, 0, 0, 0, 0, 0,
        0.3, 0.3, 0.3, r, g, b, 120, false, true, 2, false, nil, nil, false)
    draw3d(point.x, point.y, point.z + 1.5, ('%d  %s'):format(index, point.kind), 0.30, r, g, b)

    if point.radius and point.radius > 0 then
        local segments = 36
        for segment = 0, segments - 1 do
            local angle = (segment / segments) * math.pi * 2
            DrawMarker(1, point.x + math.cos(angle) * point.radius, point.y + math.sin(angle) * point.radius,
                point.z - 1.0, 0, 0, 0, 0, 0, 0, 1.0, 1.0, 1.0, r, g, b, 80, false, false, 2, false, nil, nil, false)
        end
    end
end

-- ════════════════════════════════════════════════════════════════════════════
-- START / STOP
-- ════════════════════════════════════════════════════════════════════════════

--- Start the builder for a type (new event) or a saved definition (edit).
---@param data table { type, def }
function Builder.Start(data)
    data = type(data) == 'table' and data or {}
    local def = type(data.def) == 'table' and data.def or nil
    Builder.typeId = tostring(data.type or (def and def.type) or '')
    if not EventTypes.Get(Builder.typeId) then return end

    Builder.active = true
    Builder.def = def
    Builder.points = BE.CopyPoints(def and def.points or {})
    Builder.selected = 1
    Builder.heading = GetEntityHeading(PlayerPedId())
    Builder.height = 0.0
    Builder.radius = 40.0
    Builder.stageMode = 'car'
    Builder.pending = nil
    SetNuiFocus(false, false)
    Builder.RefreshKinds()
    Builder.PushCard()

    -- if the definition already has points, start at the first kind that still needs some
    for index = 1, #Builder.kinds do
        if Builder.kinds[index].count < Builder.kinds[index].min then
            Builder.selected = index
            break
        end
    end

    Client.Send('builderFormHide')
    SetPlayerControl(PlayerId(), true, 0)
    if Builder.markerThread == nil then
        Builder.markerThread = true
        CreateThread(Builder.Loop)
    end
end

--- Stop the builder (keep the points).
---@param silent boolean|nil
function Builder.Stop(silent)
    Builder.active = false
    Builder.PushCard()
    Client.Send('builderCardHide')
    if not silent then Client.Notify(L('builder.cancelled'), 'info') end
end

-- ════════════════════════════════════════════════════════════════════════════
-- SAVE FORM
-- ════════════════════════════════════════════════════════════════════════════

--- Check every minimum, then open the NUI form (name, difficulty, settings).
---@return boolean
function Builder.Finish()
    local typeDef = EventTypes.Get(Builder.typeId)
    if not typeDef then return false end
    Builder.RefreshKinds()
    for index = 1, #Builder.kinds do
        local kind = Builder.kinds[index]
        if kind.count < kind.min then
            Client.Notify(L('builder.not_enough', { kind = kind.label }), 'error')
            return false
        end
    end
    for index = 1, #Builder.points do
        if not BE.ValidCoords(Builder.points[index]) then
            Client.Notify(L('errors.invalid_def'), 'error')
            return false
        end
    end

    local def = Builder.def or {}
    local settings = EventTypes.Settings(Builder.typeId)
    if type(def.settings) == 'table' then
        for key, value in pairs(def.settings) do settings[key] = value end
    end

    Builder.pending = {
        id = tonumber(def.id) or 0,
        type = Builder.typeId,
        name = tostring(def.name or ''),
        difficulty = tostring(def.difficulty or typeDef.difficulty),
        enabled = def.enabled ~= false,
        points = Builder.points,
        settings = settings,
    }
    Builder.active = false
    Builder.PushCard()
    Client.Send('builderCardHide')
    SetNuiFocus(true, true)
    Client.Send('builderForm', {
        def = Builder.pending,
        typeLabel = L(typeDef.label),
        difficulty = Builder.pending.difficulty,
        typeDifficulty = typeDef.difficulty,
        points = #Builder.points,
    })
    return true
end

--- Send the finished definition to the server.
---@param form table { name, difficulty, settings }
---@param callback function|nil
function Builder.Submit(form)
    if not Builder.pending then return end
    form = type(form) == 'table' and form or {}
    local def = Builder.pending
    def.name = BE.Trim(form.name, 64)
    def.difficulty = tostring(form.difficulty or def.difficulty)
    if type(form.settings) == 'table' then
        for key, value in pairs(form.settings) do def.settings[key] = value end
    end
    Builder.pending = nil
    SetNuiFocus(false, false)
    Client.Send('builderFormHide')

    Client.Request('admin:save', { def = def }, function(response)
        if type(response) == 'table' and response.ok then
            Client.Notify(L('builder.saved'), 'success')
            Client.Send('adminRefresh')
        else
            Client.Notify((type(response) == 'table' and response.error) or L('errors.save_failed'), 'error')
        end
    end)
end

--- Throw the form away and go back to building.
function Builder.CancelForm()
    Builder.pending = nil
    SetNuiFocus(false, false)
    Client.Send('builderFormHide')
    if Builder.typeId then Builder.Start({ type = Builder.typeId, def = Builder.def }) end
end

RegisterNUICallback('builder:submit', function(data, callback)
    Builder.Submit(type(data) == 'table' and data or {})
    callback({ ok = true })
end)

RegisterNUICallback('builder:cancel', function(_, callback)
    Builder.CancelForm()
    callback({ ok = true })
end)

-- ════════════════════════════════════════════════════════════════════════════
-- THE LOOP
-- ════════════════════════════════════════════════════════════════════════════

function Builder.Loop()
    local lastWheel = 0
    local lastPush = 0
    while true do
        if not Builder.active then
            Builder.markerThread = nil
            return
        end
        Wait(0)

        for index = 1, #BLOCKED_CONTROLS do
            DisableControlAction(0, BLOCKED_CONTROLS[index], true)
        end
        DisablePlayerFiring(PlayerId(), true)

        local ped = PlayerPedId()
        if ped == 0 or not DoesEntityExist(ped) or IsEntityDead(ped) then
            Builder.Stop(true)
            Client.Notify(L('builder.cancelled'), 'warning')
            return
        end

        local aimed = cameraRay()
        local kindInfo = selectedKind()
        local point = nil
        if aimed then
            point = { x = aimed.x, y = aimed.y, z = aimed.z }
            if kindInfo and kindInfo.area then
                point.z = point.z
                point.radius = Builder.radius
            end
            if kindInfo and kindInfo.kind == 'ring' then
                point.z = point.z + Builder.height
                point.height = Builder.height
            end
            point.heading = Builder.heading
        end

        -- draw every placed point and the lines between them
        for index = 1, #Builder.points do
            local placed = Builder.points[index]
            drawMarkerSet(placed, index, false)
            local previous = Builder.points[index - 1]
            if previous then
                DrawLine(previous.x, previous.y, previous.z, placed.x, placed.y, placed.z,
                    250, 204, 21, 120)
            end
        end

        -- the ghost of the next point
        if point and kindInfo then
            local ghost = {
                x = point.x, y = point.y, z = point.z,
                kind = kindInfo.kind,
                heading = Builder.heading,
                radius = kindInfo.area and Builder.radius or nil,
            }
            local info = (Config.PointKinds or {})[kindInfo.kind] or {}
            local r, g, b = BE.HexToRgb(info.colour, 250, 204, 21)
            DrawMarker(1, point.x, point.y, point.z - 0.95, 0, 0, 0, 0, 0, 0,
                2.0, 2.0, 1.2, r, g, b, 150, false, false, 2, false, nil, nil, false)
            local ghostLabel = kindInfo.label
            if kindInfo.kind == 'stage' then
                ghostLabel = ghostLabel .. ' (' .. L('builder.mode_' .. Builder.stageMode) .. ')'
            end
            draw3d(point.x, point.y, point.z + 1.6, ('%s  %d/%d'):format(ghostLabel,
                kindInfo.count, kindInfo.max), 0.34, r, g, b)
            if kindInfo.area then
                local segments = 36
                for segment = 0, segments - 1 do
                    local angle = (segment / segments) * math.pi * 2
                    DrawMarker(1, point.x + math.cos(angle) * Builder.radius,
                        point.y + math.sin(angle) * Builder.radius, point.z - 1.0,
                        0, 0, 0, 0, 0, 0, 1.0, 1.0, 1.0, r, g, b, 90, false, false, 2, false, nil, nil, false)
                end
                DrawLine(point.x - math.sin(math.rad(Builder.heading)) * 3.0,
                    point.y + math.cos(math.rad(Builder.heading)) * 3.0, point.z,
                    point.x, point.y, point.z, r, g, b, 220)
            else
                DrawLine(point.x, point.y, point.z, point.x,
                    point.y, point.z + 3.0, r, g, b, 200)
            end
        end

        -- ── keys ─────────────────────────────────────────────────────────────
        local chosen = nil
        if pressed(241) then chosen = Builder.selected - 1 end
        if pressed(242) then chosen = Builder.selected + 1 end
        if chosen then
            if chosen < 1 then chosen = #Builder.kinds end
            if chosen > #Builder.kinds then chosen = 1 end
            Builder.selected = chosen
            Builder.PushCard()
        end

        if down(44) then Builder.heading = (Builder.heading - step() * 2.0) % 360.0 end   -- Q
        if down(45) then Builder.heading = (Builder.heading + step() * 2.0) % 360.0 end   -- R
        if pressed(10) then Builder.height = Builder.height + step() end                  -- Page Up
        if pressed(11) then Builder.height = math.max(0.0, Builder.height - step()) end   -- Page Down
        if kindInfo and kindInfo.kind == 'stage' then
            -- [ and ] pick the stage vehicle instead of a radius
            local modes = { 'car', 'bike', 'foot', 'boat' }
            local function cycleMode(direction)
                local index = 1
                for position = 1, #modes do
                    if modes[position] == Builder.stageMode then index = position end
                end
                index = ((index - 1 + direction) % #modes) + 1
                Builder.stageMode = modes[index]
                Client.Notify(L('builder.mode') .. ': ' .. L('builder.mode_' .. Builder.stageMode), 'info')
            end
            if pressed(39) then cycleMode(-1) end
            if pressed(40) then cycleMode(1) end
        else
            if down(39) then Builder.radius = math.max(5.0, Builder.radius - step() * 2.0) end
            if down(40) then Builder.radius = math.min(500.0, Builder.radius + step() * 2.0) end
        end

        if pressed(38) and point and kindInfo then
            if kindInfo.count >= kindInfo.max then
                Client.Notify(L('builder.not_enough', { kind = kindInfo.label }), 'warning')
            else
                local placed = {
                    kind = kindInfo.kind,
                    x = point.x, y = point.y, z = point.z,
                    heading = Builder.heading % 360.0,
                    radius = kindInfo.area and Builder.radius or 0.0,
                    height = Builder.height,
                    mode = kindInfo.kind == 'stage' and Builder.stageMode or nil,
                }
                Builder.points[#Builder.points + 1] = placed
                Builder.RefreshKinds()
                Builder.PushCard()
            end
        end

        if pressed(48) and #Builder.points > 0 then
            table.remove(Builder.points)
            Builder.RefreshKinds()
            Builder.PushCard()
        end

        if pressed(191) then
            Builder.Finish()
        end

        for index = 1, #CANCEL_CONTROLS do
            if pressed(CANCEL_CONTROLS[index]) then
                if Bridge.UI and Bridge.UI.Confirm then
                    local yes = Bridge.UI.Confirm({
                        title = L('builder.cancel'),
                        message = L('builder.cancelled') .. '?',
                    })
                    if yes then
                        Builder.Stop()
                    end
                else
                    Builder.Stop()
                end
                break
            end
        end

        -- the side card only when the counts change
        local now = GetGameTimer()
        if now - lastPush > 800 then
            lastPush = now
            Builder.PushCard()
        end
    end
end

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    if Builder.active then
        Builder.active = false
        SetNuiFocus(false, false)
    end
end)
