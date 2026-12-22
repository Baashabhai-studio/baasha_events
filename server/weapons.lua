-- FILE: server/weapons.lua
-- Baasha Studio — baasha_events — event weapons. The client gives and removes them (GiveWeaponToPed
-- is a client native); the server decides which list a player gets.

EventWeapons = {}

--- The weapon list of a player in this run.
---@param run table
---@param src number
---@return table
function EventWeapons.List(run, src)
    local entry = (Config.EventWeapons or {})[run.typeId]
    if type(entry) ~= 'table' then return {} end
    local p = Runs.Player(run, src)
    local team = p and p.team or nil
    if team and type(entry[team]) == 'table' then return entry[team] end
    if type(entry[1]) == 'table' then return entry[1] end
    return entry
end

--- Tell the client to give the event weapons (and to block the normal weapon wheel).
---@param run table
---@param src number
function EventWeapons.Give(run, src)
    local list = EventWeapons.List(run, src)
    TriggerClientEvent('baasha_events:client:weapons', src, {
        list = list,
        ammo = (Config.Weapons and Config.Weapons.ammo) or 250,
        block = true,
        runId = run.id,
    })
end

--- Remove every event weapon (the player's own inventory is not touched).
---@param src number
function EventWeapons.Clear(src)
    TriggerClientEvent('baasha_events:client:weapons', src, { list = {}, block = false })
end
