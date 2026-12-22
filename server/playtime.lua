-- FILE: server/playtime.lua
-- Baasha Studio — baasha_events — active playtime: only minutes where the player really moved count.
-- Every 60 active minutes: a reward from the config, at most 8 per day.

Playtime = {
    tracks = {},
    started = false,
}

local HISTORY = 11          -- one sample per minute, ten minutes of history
local MOVE_LIMIT = 3.0      -- metres

--- Start tracking a player.
---@param src number
function Playtime.Loaded(src)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return end
    local coords = GetEntityCoords(ped)
    Playtime.tracks[src] = {
        history = { { x = coords.x, y = coords.y, z = coords.z, at = os.time() } },
        vehicleCoords = nil,
    }
end

---@param src number
function Playtime.Unload(src)
    Playtime.tracks[src] = nil
end

local function pushSample(track, coords)
    track.history[#track.history + 1] = {
        x = coords.x + 0.0, y = coords.y + 0.0, z = coords.z + 0.0, at = os.time(),
    }
    while #track.history > HISTORY do table.remove(track.history, 1) end
end

--- Pay the playtime reward when the next full hour of active time is reached.
---@param src number
---@param daily table
function Playtime.MaybePay(src, daily)
    local every = tonumber(Config.Playtime.rewardEveryMinutes) or 60
    local maxPerDay = tonumber(Config.Playtime.maxPerDay) or 8
    local minutes = tonumber(daily.playtime_min) or 0
    local paid = tonumber(daily.playtime_paid) or 0
    local earned = math.floor(minutes / every)
    if earned <= paid or paid >= maxPerDay then return end
    if Runs.Setting('playtimeEnabled') == false then return end

    local amount = tonumber(Runs.Setting('playtimeReward')) or 1000
    local list = { { type = 'money', account = 'bank', amount = amount } }
    local xp = 0
    for index = 1, #(Config.Playtime.reward or {}) do
        local entry = Config.Playtime.reward[index]
        if entry.type == 'xp' then xp = xp + (tonumber(entry.amount) or 0) end
    end
    if xp > 0 then list[#list + 1] = { type = 'xp', amount = xp } end

    daily.playtime_paid = paid + 1
    local summary = Rewards.Give(src, list, 'playtime_reward', true)
    Runs.Notify(src, L('playtime.reward', { minutes = minutes }), 'success')
    if PhoneApp then
        PhoneApp.Notify(src, { title = L('playtime.reward', { minutes = minutes }), text = summary.text })
    end
end

--- One minute tick for every loaded player.
function Playtime.Tick()
    local players = Bridge.Framework.GetLoadedPlayers()
    if type(players) ~= 'table' then return end
    for index = 1, #players do
        local src = players[index]
        if type(src) == 'number' then
            local ped = GetPlayerPed(src)
            if ped and ped ~= 0 then
                local track = Playtime.tracks[src]
                if not track then
                    Playtime.Loaded(src)
                    track = Playtime.tracks[src]
                end
                if track then
                    local coords = GetEntityCoords(ped)
                    local inEvent = Runs.IsInEvent(src)

                    local active = false
                    if inEvent then
                        -- inside an event the run moves the ped, that time is activity too
                        active = true
                    else
                        local oldest = track.history[1]
                        local moved = oldest and BE.Dist(coords, oldest) or 0.0
                        if moved > MOVE_LIMIT then active = true end

                        local vehicle = GetVehiclePedIsIn(ped, false)
                        if vehicle and vehicle ~= 0 then
                            local vcoords = GetEntityCoords(vehicle)
                            if track.vehicleCoords then
                                if BE.Dist(vcoords, track.vehicleCoords) > MOVE_LIMIT then active = true end
                            end
                            track.vehicleCoords = {
                                x = vcoords.x + 0.0, y = vcoords.y + 0.0, z = vcoords.z + 0.0,
                            }
                        else
                            track.vehicleCoords = nil
                        end
                    end

                    pushSample(track, coords)

                    if active and Progress then
                        Progress.AddActiveMinute(src)
                        local daily = Progress.DailyRow(src)
                        if daily then Playtime.MaybePay(src, daily) end
                    end
                end
            end
        end
    end
end

function Playtime.Boot()
    if Playtime.started then return end
    Playtime.started = true
    local players = Bridge.Framework.GetLoadedPlayers()
    if type(players) == 'table' then
        for index = 1, #players do
            if type(players[index]) == 'number' then Playtime.Loaded(players[index]) end
        end
    end
    CreateThread(function()
        while true do
            Wait(60000)
            local ok, err = pcall(Playtime.Tick)
            if not ok then print(('^1[baasha_events]^7 playtime tick failed: %s^7'):format(tostring(err))) end
        end
    end)
end
