-- FILE: client/main.lua
-- Baasha Studio — baasha_events — the player side: notice, join/leave, HUD, objectives, weapons,
-- NPC tasking, the countdown, the fades and every NUI request.

Client = {
    run = nil,
    notice = nil,
    muted = false,
    objective = nil,
    weapons = {},
    blockWeapons = false,
    npcs = {},
    pending = {},
    requestId = 0,
    lastTouch = 0,
    lastNpcCheck = 0,
    deadReported = false,
    countdown = nil,
    rod = false,
    lastTrailerAttached = nil,
}

-- declared here so the start/stop handlers below can already use it
local carriedEntity = 0
local dropCarried

local MAX_TEXT = 240

-- ════════════════════════════════════════════════════════════════════════════
-- HELPERS
-- ════════════════════════════════════════════════════════════════════════════

---@param action string
---@param data any
function Client.Send(action, data)
    SendNUIMessage({ action = action, data = data })
end

--- Tell the player something through the bridge notify.
---@param message string
---@param kind string|nil
function Client.Notify(message, kind)
    Bridge.Notify.Notify(tostring(message), kind or 'info')
end

--- One request to the server with an answer.
---@param route string
---@param payload table|nil
---@param callback function
function Client.Request(route, payload, callback)
    Client.requestId = Client.requestId + 1
    local id = Client.requestId
    Client.pending[id] = callback
    TriggerServerEvent('baasha_events:server:request', id, route, payload or {})
end

--- Send one validated gameplay action.
---@param action string
---@param data table|nil
function Client.Action(action, data)
    if not Client.run then return end
    TriggerServerEvent('baasha_events:server:action', Client.run.id, action, data or {})
end

--- Fade the screen out (true) or in (false).
---@param out boolean
function Client.Fade(out)
    if out then
        DoScreenFadeOut(400)
    else
        DoScreenFadeIn(700)
    end
end

--- Mute / unmute the notices for this session.
---@param muted boolean
function Client.SetMuted(muted)
    Client.muted = muted == true
    TriggerServerEvent('baasha_events:server:mute', Client.muted)
    Client.Notify(L(Client.muted and 'notice.muted' or 'notice.unmuted'), 'info')
end

-- ════════════════════════════════════════════════════════════════════════════
-- NUI
-- ════════════════════════════════════════════════════════════════════════════

---@param screen string
function Client.OpenPanel(screen)
    SetNuiFocus(true, true)
    Client.Send('open', { screen = screen })
end

RegisterNUICallback('be:close', function(_, callback)
    -- the page already hid itself; sending 'close' back made the page post be:close again (endless loop)
    SetNuiFocus(false, false)
    callback({ ok = true })
end)

-- Baasha Studio 2026-11-24: close the panel from another script (the trailer tool); same as the close button.
exports('ClosePanel', function()
    SetNuiFocus(false, false)
    Client.Send('close')
    return true
end)

-- Baasha Studio 2026-12-22: switch the open player page to another tab (showcase videos).
exports('DemoTab', function(tab)
    Client.Send('panelTab', { tab = tostring(tab or 'next') })
    return true
end)

RegisterNUICallback('be:request', function(data, callback)
    local route = type(data) == 'table' and tostring(data.route or '') or ''
    local payload = type(data) == 'table' and data.payload or {}
    if route == '' then
        callback({ ok = false })
        return
    end
    Client.Request(route, payload, function(response)
        if type(response) ~= 'table' then response = { ok = false } end
        callback(response)
    end)
end)

RegisterNUICallback('be:join', function(data, callback)
    local runId = type(data) == 'table' and tostring(data.runId or '') or ''
    local team = type(data) == 'table' and data.team or nil
    if team ~= 'a' and team ~= 'b' then team = nil end
    TriggerServerEvent('baasha_events:server:join', runId, team)
    callback({ ok = true })
end)

RegisterNUICallback('be:leave', function(_, callback)
    TriggerServerEvent('baasha_events:server:leave')
    callback({ ok = true })
end)

RegisterNUICallback('be:mute', function(data, callback)
    Client.SetMuted(type(data) == 'table' and data.muted == true)
    callback({ ok = true })
end)

RegisterNUICallback('be:minigame', function(data, callback)
    if Minigames then Minigames.OnResult(type(data) == 'table' and data or {}) end
    callback({ ok = true })
end)

-- the phone page asks for its data through this callback (it may be sandboxed, then the page says so)
RegisterNUICallback('phoneData', function(_, callback)
    Client.Request('phone:data', {}, function(response)
        callback(type(response) == 'table' and response.data or { ok = false })
    end)
end)

RegisterNetEvent('baasha_events:client:reply', function(id, route, response)
    local callback = Client.pending[id]
    if callback then
        Client.pending[id] = nil
        local ok, err = pcall(callback, response, route)
        if not ok then BE.Debug('request callback failed: ' .. tostring(err)) end
    end
    if route == 'admin:start' or route == 'admin:test' then
        Client.Send('adminRefresh')
    end
end)

-- ════════════════════════════════════════════════════════════════════════════
-- NOTICE, START, END
-- ════════════════════════════════════════════════════════════════════════════

RegisterNetEvent('baasha_events:client:notice', function(data)
    if type(data) ~= 'table' then return end
    Client.notice = data
    if Client.muted then return end
    Client.Send('notice', data)
end)

RegisterNetEvent('baasha_events:client:noticeHide', function()
    Client.notice = nil
    Client.Send('noticeHide')
end)

-- ════════════════════════════════════════════════════════════════════════════
-- TEAM RELATIONSHIPS (no friendly fire inside a team)
-- ════════════════════════════════════════════════════════════════════════════

local TEAM_GROUP = { a = 'BAASHA_EVT_A', b = 'BAASHA_EVT_B' }

---@param team string
local function setTeamRelationship(team)
    local ped = PlayerPedId()
    local mine = GetHashKey(TEAM_GROUP[team] or 'PLAYER')
    local other = GetHashKey(team == 'b' and TEAM_GROUP.a or TEAM_GROUP.b)
    local players = GetHashKey('PLAYER')
    SetPedRelationshipGroupHash(ped, mine)
    SetRelationshipBetweenGroups(0, mine, mine)
    SetRelationshipBetweenGroups(5, mine, other)
    SetRelationshipBetweenGroups(5, other, mine)
    SetRelationshipBetweenGroups(0, mine, players)
    SetRelationshipBetweenGroups(0, players, mine)
end

local function resetTeamRelationship()
    SetPedRelationshipGroupHash(PlayerPedId(), GetHashKey('PLAYER'))
    SetRelationshipBetweenGroups(1, GetHashKey('PLAYER'), GetHashKey('PLAYER'))
end

RegisterNetEvent('baasha_events:client:start', function(data)
    if type(data) ~= 'table' then return end
    Client.run = data
    Client.objective = nil
    Client.notice = nil
    Client.Send('noticeHide')
    HUD.Set(nil)
    Client.Send('hudShow', data)
    DoScreenFadeOut(200)
    Wait(250)
    DoScreenFadeIn(600)

    if data.combat then
        Client.Notify(L('hud.get_ready'), 'info')
    end
    if data.teams and data.team then
        setTeamRelationship(data.team)
    end

    local handler = EventTypes.ClientHandler(tostring(data.type or ''))
    if handler and type(handler.start) == 'function' then
        local ok, err = pcall(handler.start, data)
        if not ok then BE.Debug('client type start failed: ' .. tostring(err)) end
    end

    -- races: 3-2-1-GO (the server unfreezes the vehicles)
    if data.settings and data.settings.mode and data.settings.mode ~= 'foot' then
        Client.Countdown()
    end
end)

RegisterNetEvent('baasha_events:client:stop', function(data)
    if Client.run then
        local handler = EventTypes.ClientHandler(tostring(Client.run.type or ''))
        if handler and type(handler.stop) == 'function' then pcall(handler.stop) end
    end
    Client.run = nil
    Client.objective = nil
    resetTeamRelationship()
    dropCarried()
    HUD.Set(nil)
    HUD.ClearExtras()
    Client.Send('hudHide')
    Client.Send('resultsHide')
    if Client.RemoveRod then Client.RemoveRod() end
end)

RegisterNetEvent('baasha_events:client:hud', function(data)
    if type(data) ~= 'table' then return end
    if Client.run then Client.run.timeLeft = data.timeLeft end
    Client.Send('hud', data)
end)

RegisterNetEvent('baasha_events:client:hudHide', function()
    Client.Send('hudHide')
end)

RegisterNetEvent('baasha_events:client:results', function(data)
    if type(data) ~= 'table' then return end
    Client.Send('results', data)
end)

RegisterNetEvent('baasha_events:client:objective', function(data)
    Client.objective = data
    HUD.Set(data)
end)

RegisterNetEvent('baasha_events:client:fade', function(out)
    Client.Fade(out == true)
end)

RegisterNetEvent('baasha_events:client:returned', function(data)
    HUD.Set(nil)
    HUD.ClearExtras()
    if type(data) == 'table' and data.health then
        SetEntityHealth(PlayerPedId(), data.health)
    end
    DoScreenFadeIn(700)
end)

RegisterNetEvent('baasha_events:client:setHealth', function(value)
    SetEntityHealth(PlayerPedId(), tonumber(value) or 200)
end)

--- Wait (max 3 s) until a networked entity from the server exists on this client.
local function entityFromNet(netId)
    netId = tonumber(netId)
    if not netId then return 0 end
    local deadline = GetGameTimer() + 3000
    while GetGameTimer() < deadline do
        if NetworkDoesNetworkIdExist(netId) then
            local entity = NetworkGetEntityFromNetworkId(netId)
            if entity ~= 0 and DoesEntityExist(entity) then return entity end
        end
        Wait(50)
    end
    return 0
end

-- Vehicle setup the server cannot do (ground snap, trailer hook): only the network owner does it.
RegisterNetEvent('baasha_events:client:vehicleSetup', function(data)
    if type(data) ~= 'table' then return end
    local vehicle = entityFromNet(data.netId)
    if vehicle == 0 or NetworkGetEntityOwner(vehicle) ~= PlayerId() then return end
    if data.ground then SetVehicleOnGroundProperly(vehicle) end
    if data.trailerNet then
        local trailer = entityFromNet(data.trailerNet)
        if trailer ~= 0 then AttachVehicleToTrailer(vehicle, trailer, 1.0) end
    end
end)

RegisterNetEvent('baasha_events:client:attachTrailer', function(data)
    if type(data) ~= 'table' then return end
    local truck, trailer = entityFromNet(data.truckNet), entityFromNet(data.trailerNet)
    if truck ~= 0 and trailer ~= 0 then AttachVehicleToTrailer(truck, trailer, 1.0) end
end)

RegisterNetEvent('baasha_events:client:raceGo', function()
    Client.Send('countdown', { value = 'go' })
    Client.Notify('GO', 'success')
end)

RegisterNetEvent('baasha_events:client:respawn', function(data)
    local ped = PlayerPedId()
    if IsEntityDead(ped) then
        NetworkResurrectLocalPlayer(data.x, data.y, data.z, data.heading or 0.0, true, true, false)
        ped = PlayerPedId()
    end
    local vehicleNet = tonumber(data.vehicleNet) or 0
    if vehicleNet > 0 and NetworkDoesNetworkIdExist(vehicleNet) then
        local vehicle = NetworkGetEntityFromNetworkId(vehicleNet)
        if DoesEntityExist(vehicle) then
            SetPedIntoVehicle(ped, vehicle, -1)
        else
            SetEntityCoords(ped, data.x, data.y, data.z, false, false, false, false)
        end
    else
        SetEntityCoords(ped, data.x, data.y, data.z, false, false, false, false)
    end
    SetEntityHeading(ped, data.heading or 0.0)
    SetEntityHealth(ped, 200)
    SetPedArmour(ped, 100)
    ClearPedBloodDamage(ped)
    DoScreenFadeIn(500)
end)

RegisterNetEvent('baasha_events:client:downed', function()
    DoScreenFadeOut(200)
    Wait(300)
    DoScreenFadeIn(500)
end)

-- GTA has no fishing rod weapon: the rod is a prop held in the right hand.
local rodProp = 0

local function removeRod()
    if rodProp ~= 0 and DoesEntityExist(rodProp) then
        DetachEntity(rodProp, true, true)
        DeleteEntity(rodProp)
    end
    rodProp = 0
    Client.rod = false
end
Client.RemoveRod = removeRod

RegisterNetEvent('baasha_events:client:giveRod', function(active)
    removeRod()
    if not active then return end
    local model = GetHashKey('prop_fishing_rod_01')
    RequestModel(model)
    local timeout = GetGameTimer() + 5000
    while not HasModelLoaded(model) and GetGameTimer() < timeout do Wait(50) end
    if not HasModelLoaded(model) then return end
    local ped = PlayerPedId()
    local coords = GetEntityCoords(ped)
    rodProp = CreateObject(model, coords.x, coords.y, coords.z, false, false, false)
    SetModelAsNoLongerNeeded(model)
    if rodProp == 0 then return end
    SetEntityCollision(rodProp, false, false)
    AttachEntityToEntity(rodProp, ped, GetPedBoneIndex(ped, 60309), 0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
        true, true, false, true, 1, true)
    Client.rod = true
end)

--- 3 - 2 - 1 - GO on the HUD.
function Client.Countdown()
    Client.countdown = true
    CreateThread(function()
        for value = 3, 1, -1 do
            Client.Send('countdown', { value = value })
            Wait(1000)
        end
        Client.countdown = false
        Client.Send('countdown', { value = 'go' })
    end)
end

-- ════════════════════════════════════════════════════════════════════════════
-- CARRYING (save_npc): the hurt NPC rides on the carrier's back
-- ════════════════════════════════════════════════════════════════════════════

dropCarried = function()
    if carriedEntity ~= 0 and DoesEntityExist(carriedEntity) then
        DetachEntity(carriedEntity, true, true)
        ClearPedTasks(PlayerPedId())
    end
    carriedEntity = 0
end

RegisterNetEvent('baasha_events:client:carry', function(data)
    if type(data) ~= 'table' then return end
    dropCarried()
    if data.active ~= true then return end
    local netId = tonumber(data.netId) or 0
    if netId == 0 or not NetworkDoesNetworkIdExist(netId) then return end
    local entity = NetworkGetEntityFromNetworkId(netId)
    if not entity or entity == 0 or not DoesEntityExist(entity) then return end
    carriedEntity = entity
    local ped = PlayerPedId()
    RequestAnimDict('anim@heists@box_carry@')
    CreateThread(function()
        local deadline = GetGameTimer() + 1500
        while not HasAnimDictLoaded('anim@heists@box_carry@') and GetGameTimer() < deadline do Wait(10) end
        if carriedEntity ~= entity or not DoesEntityExist(entity) then return end
        AttachEntityToEntity(entity, ped, GetPedBoneIndex(ped, 24818), 0.0, -0.3, 0.0,
            0.0, 0.0, 0.0, false, false, false, false, 2, true)
        TaskPlayAnim(ped, 'anim@heists@box_carry@', 'idle', 8.0, -8.0, -1, 49, 0, false, false, false)
    end)
end)
-- ════════════════════════════════════════════════════════════════════════════
-- WEAPONS AND NPCS
-- ════════════════════════════════════════════════════════════════════════════

RegisterNetEvent('baasha_events:client:weapons', function(data)
    local ped = PlayerPedId()
    RemoveAllPedWeapons(ped, true)
    Client.weapons = {}
    Client.blockWeapons = data and data.block == true

    local list = type(data) == 'table' and data.list or {}
    for index = 1, #list do
        local weapon = list[index]
        if type(weapon) == 'string' then
            local hash = GetHashKey(weapon)
            if IsWeaponValid(hash) then
                GiveWeaponToPed(ped, hash, (data and data.ammo) or 250, false, true)
                Client.weapons[#Client.weapons + 1] = hash
            end
        end
    end
    SetCurrentPedWeapon(ped, GetHashKey('WEAPON_UNARMED'), true)
    if #Client.weapons > 0 then SetCurrentPedWeapon(ped, Client.weapons[1], true) end
end)

RegisterNetEvent('baasha_events:client:npc', function(data)
    if type(data) ~= 'table' then return end
    local netId = tonumber(data.netId) or 0
    if netId == 0 then return end
    Client.npcs[netId] = {
        kind = tostring(data.kind or 'enemy'),
        hostile = data.hostile == true,
        accuracy = tonumber(data.accuracy) or 30,
        health = tonumber(data.health) or 200,
        invincible = data.invincible == true,
        clipset = data.clipset,
        setupDone = false,
    }
end)

RegisterNetEvent('baasha_events:client:npcRemove', function(netId)
    Client.npcs[tonumber(netId) or 0] = nil
end)

--- Task the NPCs this client owns and report the ones that died.
local function npcTick()
    local now = GetGameTimer()
    if now - (Client.lastNpcCheck or 0) < 1000 then return end
    Client.lastNpcCheck = now
    local mine = PlayerId()
    for netId, data in pairs(Client.npcs) do
        if NetworkDoesNetworkIdExist(netId) then
            local entity = NetworkGetEntityFromNetworkId(netId)
            if DoesEntityExist(entity) then
                if GetEntityHealth(entity) <= 0 then
                    Client.npcs[netId] = nil
                    Client.Action('kill', { netId = netId })
                else
                    local owner = NetworkGetEntityOwner(entity)
                    if owner == mine then
                        if not data.setupDone then
                            data.setupDone = true
                            SetEntityAsMissionEntity(entity, true, true)
                            SetBlockingOfNonTemporaryEvents(entity, true)
                            SetPedCanEvasiveDive(entity, false)
                            SetPedFleeAttributes(entity, 0, false)
                            SetPedCombatAttributes(entity, 46, true)
                            SetPedCombatAttributes(entity, 5, true)
                            local accuracy = tonumber(data.accuracy) or 30
                            local ability = 0
                            if accuracy > 30 then ability = 1 end
                            if accuracy > 60 then ability = 2 end
                            SetPedCombatAbility(entity, ability)
                            SetPedCombatRange(entity, 2)
                            SetPedCombatMovement(entity, 2)
                            SetPedAlertness(entity, 3)
                            SetEntityHealth(entity, data.health)
                            if data.invincible then
                                SetEntityInvincible(entity, true)
                            end
                            if data.clipset then
                                RequestAnimSet(data.clipset)
                                local deadLine = GetGameTimer() + 1000
                                while not HasAnimSetLoaded(data.clipset) and GetGameTimer() < deadLine do Wait(10) end
                                if HasAnimSetLoaded(data.clipset) then
                                    SetPedMovementClipset(entity, data.clipset, 1.0)
                                end
                            end
                            if data.kind == 'hostage' then
                                SetPedCanPlayAmbientAnims(entity, true)
                            end
                        end
                        if data.hostile then
                            TaskCombatHatedTargetsAroundPed(entity, 80.0, 0)
                        end
                    end
                end
            else
                Client.npcs[netId] = nil
            end
        else
            Client.npcs[netId] = nil
        end
    end
end

-- the engine's damage event is the most reliable kill signal; the server still checks the victim
AddEventHandler('gameEventTriggered', function(name, args)
    if name ~= 'CEventNetworkEntityDamage' then return end
    local victim = args[1]
    local isDead = args[4] == 1
    if not isDead or not victim then return end
    for netId in pairs(Client.npcs) do
        if NetworkDoesNetworkIdExist(netId) then
            local entity = NetworkGetEntityFromNetworkId(netId)
            if entity == victim then
                Client.npcs[netId] = nil
                Client.Action('kill', { netId = netId })
                return
            end
        end
    end
end)

-- ════════════════════════════════════════════════════════════════════════════
-- OBJECTIVE INTERACTION
-- ════════════════════════════════════════════════════════════════════════════

local PROGRESS = {
    depot = 1500, drop = 1500, treasure = 3500, trailer = 1500, npc = 1500,
    hostage = 1200, vault = 3000, loot = 2500,
}

local ACTION_OF = {
    depot = 'pickup', drop = 'deliver', treasure = 'dig', trailer = 'attach',
    target = 'photo', npc = 'find_npc', hostage = 'free', vault = 'vault',
    loot = 'loot', escape = 'escape', dest = 'reach', extract = 'extract',
    hospital = 'deliver_patient',
}

local TEXT_OF = {
    depot = 'point.depot', drop = 'point.drop', treasure = 'point.treasure',
    trailer = 'point.trailer', target = 'point.target', npc = 'point.npc',
    hostage = 'point.hostage', vault = 'point.vault', loot = 'point.loot',
    escape = 'point.escape', dest = 'point.dest', extract = 'point.extract',
    zone = 'point.zone',
}

--- Check that the camera is aimed at a point: within the angle and with a clear line.
---@param point table
---@param maxDistance number
---@param maxAngle number
---@return boolean, string|nil
function Client.Aimed(point, maxDistance, maxAngle)
    local cam = GetGameplayCamCoord()
    local rotation = GetGameplayCamRot(2)
    local rx, rz = math.rad(rotation.x), math.rad(rotation.z)
    local cosX = math.cos(rx)
    local direction = {
        x = -math.sin(rz) * cosX,
        y = math.cos(rz) * cosX,
        z = math.sin(rx),
    }
    local target = { x = point.x - cam.x, y = point.y - cam.y, z = point.z - cam.z }
    local length = math.sqrt(target.x * target.x + target.y * target.y + target.z * target.z)
    if length < 0.1 or length > maxDistance then return false, 'too_far' end
    local dot = (target.x * direction.x + target.y * direction.y + target.z * direction.z) / length
    local angle = math.deg(math.acos(BE.Clamp(dot, -1.0, 1.0)))
    if angle > maxAngle then return false, 'aim' end

    local handle = StartShapeTestRay(cam.x, cam.y, cam.z, point.x, point.y, point.z, 17, PlayerPedId(), 0)
    local _, hit, coords = GetShapeTestResult(handle)
    if hit == 1 and coords then
        local hitDistance = #(vec3(coords.x, coords.y, coords.z) - vec3(point.x, point.y, point.z))
        if hitDistance > 4.0 then return false, 'blocked' end
    end
    return true, nil
end

--- Run the generic interaction of the current objective (called every frame).
local function interact()
    local objective = Client.objective
    if not objective or not Client.run then
        HUD.HideText()
        return
    end

    local kind = tostring(objective.kind or '')
    local distance = HUD.Distance()
    local reach = HUD.InteractDistance(objective)

    local handler = EventTypes.ClientHandler(tostring(Client.run.type or ''))
    if handler and type(handler.draw) == 'function' then
        local ok, err = pcall(handler.draw, { objective = objective, distance = distance, run = Client.run })
        if not ok then BE.Debug('type draw failed: ' .. tostring(err)) end
    end

    if distance > reach then
        HUD.HideText()
        return
    end

    -- zone objectives have their own interaction (the fishing minigame)
    if kind == 'zone' then
        if handler and type(handler.interact) == 'function' then
            if IsControlJustPressed(0, 38) or IsDisabledControlJustPressed(0, 38) then
                local ok, err = pcall(handler.interact, { objective = objective, run = Client.run })
                if not ok then BE.Debug('type interact failed: ' .. tostring(err)) end
            end
            return
        end
    end

    local action = ACTION_OF[kind]
    local label = L(TEXT_OF[kind] or ('point.' .. kind))
    HUD.ShowText('[E] ' .. label)

    if not (IsControlJustPressed(0, 38) or IsDisabledControlJustPressed(0, 38)) then return end

    if kind == 'target' then
        local aimed, problem = Client.Aimed(objective, (Config.Photo and Config.Photo.maxDistance) or 25.0,
            (Config.Photo and Config.Photo.maxAngle) or 35.0)
        if not aimed then
            Client.Notify(L('hud.photo'), 'warning')
            return
        end
        Client.Action('photo', { index = tonumber(objective.index) or 0 })
        local photoHandler = EventTypes.ClientHandler(tostring(Client.run and Client.run.type or ''))
        if photoHandler and type(photoHandler.shutter) == 'function' then pcall(photoHandler.shutter) end
        return
    end

    if not action then return end

    local duration = PROGRESS[kind] or 0
    if duration > 0 then
        local done = Bridge.UI.Progress({
            duration = duration,
            label = label .. '...',
            canCancel = true,
            disable = { move = true, combat = true },
        })
        if not done then return end
    end

    Client.Action(action, {
        index = tonumber(objective.index) or 0,
        netId = 0,
    })
end

-- ════════════════════════════════════════════════════════════════════════════
-- THE FRAME LOOP (Wait(0) only while something is being drawn or read)
-- ════════════════════════════════════════════════════════════════════════════

local function frame()
    HUD.Draw()
    interact()
    npcTick()

    if Client.blockWeapons then
        for index = 157, 162 do DisableControlAction(0, index, true) end
        DisableControlAction(0, 37, true)
    end

    -- an air race crash: tell the server, it handles the penalty and the respawn
    if Client.run and Client.run.settings and Client.run.settings.mode == 'air' then
        if IsEntityDead(PlayerPedId()) and not Client.deadReported then
            Client.deadReported = true
            Client.Action('crash', {})
            CreateThread(function()
                Wait(6000)
                Client.deadReported = false
            end)
        end
    end
end

CreateThread(function()
    while true do
        if Client.run or Client.objective then
            frame()
            Wait(0)
        else
            Wait(500)
        end
    end
end)

RegisterNetEvent('baasha_events:client:touchObjective', function()
    local objective = Client.objective
    if not objective then return end
    local kind = tostring(objective.kind or '')
    if kind ~= 'checkpoint' and kind ~= 'finish' and kind ~= 'ring' then return end
    local now = GetGameTimer()
    if now - (Client.lastTouch or 0) < 1200 then return end
    Client.lastTouch = now
    Client.Action('checkpoint', {})
end)

-- ════════════════════════════════════════════════════════════════════════════
-- CLIENT TYPE UPDATES (once per second while in a run)
-- ════════════════════════════════════════════════════════════════════════════

CreateThread(function()
    while true do
        Wait(1000)
        if Client.run then
            local handler = EventTypes.ClientHandler(tostring(Client.run.type or ''))
            if handler and type(handler.onUpdate) == 'function' then
                local ok, err = pcall(handler.onUpdate, {
                    run = Client.run,
                    objective = Client.objective,
                    timeLeft = Client.run.timeLeft,
                })
                if not ok then BE.Debug('client type update failed: ' .. tostring(err)) end
            end
        end
    end
end)

-- ════════════════════════════════════════════════════════════════════════════
-- DEAD STATE REPORT (the server uses it for the join check)
-- ════════════════════════════════════════════════════════════════════════════

CreateThread(function()
    while true do
        Wait(5000)
        local ped = PlayerPedId()
        local dead = (ped == 0) or IsEntityDead(ped) or IsPedFatallyInjured(ped)
        TriggerServerEvent('baasha_events:server:state', dead)
    end
end)

-- ════════════════════════════════════════════════════════════════════════════
-- TRUCKING TRAILER STATE REPORT (every 1500 ms only when changed)
-- ════════════════════════════════════════════════════════════════════════════

CreateThread(function()
    while true do
        Wait(1500)
        if Client.run and Client.run.type == 'trucking' then
            local ped = PlayerPedId()
            local veh = GetVehiclePedIsIn(ped, false)
            if veh ~= 0 and DoesEntityExist(veh) and GetPedInVehicleSeat(veh, -1) == ped then
                local attached = IsVehicleAttachedToTrailer(veh)
                if attached ~= Client.lastTrailerAttached then
                    Client.lastTrailerAttached = attached
                    Client.Action('trailerState', { attached = attached })
                end
            else
                Client.lastTrailerAttached = nil
            end
        else
            Client.lastTrailerAttached = nil
        end
    end
end)

-- ════════════════════════════════════════════════════════════════════════════
-- COMMANDS AND THE KEY
-- ════════════════════════════════════════════════════════════════════════════

local function joinCurrent()
    if Client.run then
        Client.Notify(L('errors.already_in_event'), 'error')
        return
    end
    if not Client.notice then
        Client.Notify(L('errors.no_event'), 'error')
        return
    end
    TriggerServerEvent('baasha_events:server:join', Client.notice.runId, nil)
end

RegisterCommand('baasha_join', joinCurrent, false)
RegisterKeyMapping('baasha_join', 'Join the event', 'keyboard', tostring(Config.JoinKey or 'F7'))

RegisterCommand('join', joinCurrent, false)
RegisterCommand('leave', function()
    TriggerServerEvent('baasha_events:server:leave')
end, false)
RegisterCommand('eventmute', function()
    Client.SetMuted(not Client.muted)
end, false)
RegisterCommand('events', function()
    Client.OpenPanel('panel')
end, false)
RegisterCommand('eventsadmin', function()
    Client.Request('admin:overview', {}, function(response)
        if type(response) == 'table' and response.ok then
            SetNuiFocus(true, true)
            Client.Send('open', { screen = 'admin', data = response.data })
        else
            Client.Notify((type(response) == 'table' and response.error) or L('errors.not_admin'), 'error')
        end
    end)
end, false)

-- join from the notice card / panel button already goes through be:join / be:request

-- ════════════════════════════════════════════════════════════════════════════
-- RESOURCE STOP
-- ════════════════════════════════════════════════════════════════════════════

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    SetNuiFocus(false, false)
    HUD.Set(nil)
    HUD.ClearExtras()
    if Client.RemoveRod then Client.RemoveRod() end
end)
