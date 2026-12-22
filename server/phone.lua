-- FILE: server/phone.lua
-- Baasha Studio — baasha_events — the Baasha Phone app registration and its notifications.
-- Everything here is wrapped in pcall and works when baasha_phone is not installed.

PhoneApp = {
    registered = false,
    muted = {},
}

--- true when the phone resource is running.
---@return boolean
function PhoneApp.Supports()
    return GetResourceState('baasha_phone') == 'started'
end

--- Call one phone export safely.
---@param name string
---@param ... any
---@return boolean, any
local function phoneCall(name, ...)
    if not PhoneApp.Supports() then return false, 'no_phone' end
    local phone = exports.baasha_phone
    if not phone then return false, 'no_phone' end
    local ok, result = pcall(function(...)
        return phone[name](phone, ...)
    end, ...)
    if not ok then
        BE.Debug(('phone export %s failed: %s'):format(tostring(name), tostring(result)))
        return false, 'failed'
    end
    return true, result
end

--- Register the app with the phone (icon = html/img/app.png, our logo on a square tile).
function PhoneApp.Register()
    PhoneApp.wanted = true
    if not PhoneApp.Supports() then
        BE.Debug('baasha_phone is not started, the phone app is off')
        return false
    end
    local app = {
        id = Config.Phone.appId or 'events',
        label = Config.Phone.label or 'Events',
        ui = Config.Phone.page or 'nui://baasha_events/html/phone/index.html',
        icon = Config.Phone.icon,
        preinstalled = true,
    }
    local ok, result = phoneCall('AddApp', app)
    PhoneApp.registered = ok and result ~= false
    if PhoneApp.registered then
        BE.Debug('phone app registered')
    else
        print('^3[baasha_events]^7 the phone app could not be registered, everything else still works.^7')
    end
    return PhoneApp.registered
end

--- Remove the app from the phone.
function PhoneApp.Unregister()
    if not PhoneApp.Supports() then return end
    phoneCall('RemoveApp', Config.Phone.appId or 'events')
    PhoneApp.registered = false
end

--- A phone notification (only when the phone is running and the player did not mute).
---@param src number
---@param data table { title, text }
---@return boolean
function PhoneApp.Notify(src, data)
    if not src or src <= 0 then return false end
    if PhoneApp.muted[src] == true then return false end
    if not PhoneApp.Supports() then return false end
    local payload = {
        app = Config.Phone.appId or 'events',
        title = BE.Trim(data and data.title, 80),
        text = BE.Trim(data and data.text, 180),
    }
    if payload.title == '' then payload.title = Config.Phone.label or 'Events' end
    local ok, result = phoneCall('SendNotification', src, payload)
    return ok and result ~= false
end

--- The notice notification for one event.
---@param src number
---@param run table
function PhoneApp.Notice(src, run)
    if not run or PhoneApp.muted[src] == true then return end
    PhoneApp.Notify(src, {
        title = L('notice.title'),
        text = L('phone.notice_title', {
            name = run.name,
            time = BE.FormatTime(math.max(0, (run.startsAt or os.time()) - os.time())),
        }),
    })
end

--- The data the phone page asks for.
---@param src number
---@return table
function PhoneApp.Data(src)
    local data = {
        next = Progress and Progress.NextEventData() or Scheduler.NextInfo(),
        profile = Progress and Progress.ProfileData(src) or {},
        missions = Progress and Progress.MissionsData(src) or { missions = {} },
        running = {},
        server = 'Baasha',
    }
    local events = GlobalState.baashaEvents
    if events and type(events.running) == 'table' then data.running = events.running end
    return data
end

--- The client reports its mute state (per session, per player).
RegisterNetEvent('baasha_events:server:mute', function(muted)
    local src = source
    if not src or src <= 0 then return end
    PhoneApp.muted[src] = muted == true
end)

AddEventHandler('playerDropped', function()
    PhoneApp.muted[source] = nil
end)

-- the phone may start after this resource: register again when it does
AddEventHandler('onResourceStart', function(resource)
    if resource ~= 'baasha_phone' or PhoneApp.wanted ~= true then return end
    CreateThread(function()
        Wait(1500)
        PhoneApp.Register()
    end)
end)

AddEventHandler('onResourceStop', function(resource)
    if resource == 'baasha_phone' then PhoneApp.registered = false end
end)
