-- FILE: client/admin.lua
-- Baasha Studio — baasha_events — the admin page bridge: opening the builder, closing the page before
-- an in-world action, and one callback for every admin request.

--- Close the page and give the game its controls back.
local function closePage()
    SetNuiFocus(false, false)
    Client.Send('close')
end

--- Run one admin request and tell the player when it failed.
---@param route string
---@param payload table|nil
---@param close boolean|nil
---@param callback function|nil
local function adminRequest(route, payload, close, callback)
    if close then closePage() end
    Client.Request(route, payload or {}, function(response)
        if type(response) ~= 'table' then response = { ok = false } end
        if not response.ok and response.error then
            Client.Notify(tostring(response.error), 'error')
        end
        if type(callback) == 'function' then callback(response) end
    end)
end

RegisterNUICallback('admin:action', function(data, callback)
    local route = type(data) == 'table' and tostring(data.route or '') or ''
    if route == '' then
        callback({ ok = false })
        return
    end
    local payload = type(data) == 'table' and data.payload or {}
    local close = type(data) == 'table' and data.close == true
    adminRequest(route, payload, close, nil)
    callback({ ok = true })
end)

RegisterNUICallback('admin:new', function(data, callback)
    local typeId = type(data) == 'table' and tostring(data.type or '') or ''
    if typeId == '' or not EventTypes.Get(typeId) then
        callback({ ok = false })
        return
    end
    closePage()
    Wait(150)
    Builder.Start({ type = typeId })
    callback({ ok = true })
end)

RegisterNUICallback('admin:edit', function(data, callback)
    local def = type(data) == 'table' and data.def or nil
    if type(def) ~= 'table' or type(def.type) ~= 'string' then
        callback({ ok = false })
        return
    end
    closePage()
    Wait(150)
    Builder.Start({ type = def.type, def = def })
    callback({ ok = true })
end)

RegisterNUICallback('admin:close', function(_, callback)
    closePage()
    callback({ ok = true })
end)

RegisterNUICallback('admin:openPanel', function(_, callback)
    Client.OpenPanel('panel')
    callback({ ok = true })
end)
