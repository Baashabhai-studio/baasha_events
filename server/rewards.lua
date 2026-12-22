-- FILE: server/rewards.lua
-- Baasha Studio — baasha_events — paying rewards. Money and items only from the server, only at the
-- end of a run, always inside the daily caps.

Rewards = {}

--- The reward list of one place in a run (type settings can override the config).
---@param run table
---@param place number
---@return table
function Rewards.ListFor(run, place)
    local override = run.settings.rewards
    if type(override) == 'table' then
        local key = place == 1 and 'first' or place == 2 and 'second' or place == 3 and 'third' or 'finished'
        if type(override[key]) == 'table' then return override[key] end
        if type(override[place]) == 'table' then return override[place] end
    end
    local byDifficulty = Config.Rewards[run.difficulty] or Config.Rewards.normal
    if place >= 1 and place <= 3 and type(byDifficulty[place]) == 'table' then return byDifficulty[place] end
    return byDifficulty.finished or {}
end

--- The XP of one place (type settings win, then the config).
---@param run table
---@param place number
---@return number
function Rewards.XPFor(run, place)
    local tableXp = run.settings.xp
    if type(tableXp) == 'table' then
        local value = tableXp[place] or (place > 3 and tableXp.finished) or tableXp.default
        if value then return math.floor(tonumber(value) or 0) end
    end
    if place == 1 then return math.floor((Config.XP.perPlace or {})[1] or 120) end
    if place == 2 then return math.floor((Config.XP.perPlace or {})[2] or 80) end
    if place == 3 then return math.floor((Config.XP.perPlace or {})[3] or 60) end
    return math.floor(Config.XP.finished or 35)
end

--- True when the place was a real finish (a place inside the results, not a DNF).
---@param run table
---@param src number
---@return boolean
local function finished(run, src)
    local p = Runs.Player(run, src)
    return p and p.finished == true
end

--- Pay one reward list to one player, inside the daily caps.
--- opts = { applyCap = boolean, reason = string }
---@param src number
---@param list table
---@param opts table|nil
---@return table summary { money, items, xp, text, capped, list }
function Rewards.Grant(src, list, opts)
    opts = type(opts) == 'table' and opts or {}
    local summary = { money = 0, items = 0, xp = 0, text = '', capped = false, list = {} }
    if type(list) ~= 'table' then return summary end

    local daily = Progress and Progress.DailyRow and Progress.DailyRow(src) or nil
    local moneyCap = tonumber(Runs.Setting('moneyCap')) or Config.DailyCaps.money
    local itemsCap = tonumber(Runs.Setting('itemsCap')) or Config.DailyCaps.items
    local applyCap = opts.applyCap ~= false

    local parts = {}
    for index = 1, #list do
        local entry = list[index]
        if type(entry) == 'table' then
            local kind = tostring(entry.type or '')
            if kind == 'money' then
                local amount = math.floor(tonumber(entry.amount) or 0)
                if amount > 0 then
                    local room = amount
                    if applyCap and daily then
                        room = math.max(0, moneyCap - (tonumber(daily.money) or 0))
                        if room < amount then summary.capped = true end
                        room = math.min(room, amount)
                    end
                    if room > 0 then
                        local account = tostring(entry.account or 'bank')
                        local ok = Bridge.Money.Add(src, account, room, opts.reason or 'event_reward')
                        if ok == false then
                            -- a framework that refuses the account: try bank once
                            ok = Bridge.Money.Add(src, 'bank', room, opts.reason or 'event_reward')
                        end
                        if ok ~= false then
                            summary.money = summary.money + room
                            summary.list[#summary.list + 1] = { type = 'money', amount = room, account = account }
                            parts[#parts + 1] = L('reward.money', {
                                currency = Config.Currency or '$', amount = BE.Comma(room),
                            })
                            if Progress and Progress.AddDailyMoney then Progress.AddDailyMoney(src, room) end
                        end
                    end
                end
            elseif kind == 'item' then
                local name = BE.Trim(entry.name, 64)
                local count = math.max(1, math.floor(tonumber(entry.count) or 1))
                if name ~= '' then
                    local room = count
                    if applyCap and daily then
                        room = math.max(0, itemsCap - (tonumber(daily.items) or 0))
                        if room < count then summary.capped = true end
                        room = math.min(room, count)
                    end
                    if room > 0 then
                        local canCarry = Bridge.Inventory.CanCarry(src, name, room)
                        if canCarry ~= false then
                            local added = Bridge.Inventory.Add(src, name, room)
                            if added ~= false then
                                summary.items = summary.items + room
                                summary.list[#summary.list + 1] = { type = 'item', name = name, count = room }
                                parts[#parts + 1] = L('reward.item', {
                                    count = room,
                                    item = tostring(Bridge.Inventory.GetItemLabel(name) or name),
                                })
                                if Progress and Progress.AddDailyItem then Progress.AddDailyItem(src, room) end
                            else
                                canCarry = false
                            end
                        end
                        if canCarry == false then
                            -- it does not fit: pay the value as money instead and say so
                            local value = math.floor((tonumber(entry.value) or 0) * room)
                            if value > 0 then
                                local room2 = value
                                if applyCap and daily then
                                    room2 = math.max(0, moneyCap - (tonumber(daily.money) or 0))
                                    if room2 < value then summary.capped = true end
                                    room2 = math.min(room2, value)
                                end
                                if room2 > 0 and Bridge.Money.Add(src, 'bank', room2, 'event_reward_item') ~= false then
                                    summary.money = summary.money + room2
                                    summary.list[#summary.list + 1] = { type = 'money', amount = room2, account = 'bank' }
                                    parts[#parts + 1] = L('reward.money', {
                                        currency = Config.Currency or '$', amount = BE.Comma(room2),
                                    })
                                    Runs.Notify(src, L('errors.cannot_carry'), 'warning')
                                    if Progress and Progress.AddDailyMoney then Progress.AddDailyMoney(src, room2) end
                                end
                            end
                        end
                    end
                end
            elseif kind == 'xp' then
                local amount = math.floor(tonumber(entry.amount) or 0)
                if amount > 0 then
                    summary.xp = summary.xp + amount
                    parts[#parts + 1] = L('reward.xp', { amount = amount })
                end
            end
        end
    end

    summary.text = #parts > 0 and table.concat(parts, ' + ') or L('reward.none')
    if summary.capped then summary.text = summary.text .. '  (' .. L('results.capped') .. ')' end
    return summary
end

--- Pay every finisher of a run. Returns [src] = summary.
---@param run table
---@param results table
---@return table
function Rewards.PayRun(run, results)
    local paid = {}
    for index = 1, #results do
        local row = results[index]
        local src = row.src
        if src and Runs.Player(run, src) then
            local didFinish = finished(run, src)
            local summary
            if didFinish then
                summary = Rewards.Grant(src, Rewards.ListFor(run, row.place), {
                    applyCap = true, reason = 'event_reward',
                })
            else
                summary = { money = 0, items = 0, xp = 0, text = L('reward.none'), capped = false, list = {} }
            end

            if didFinish then
                local placeXp = Rewards.XPFor(run, row.place)
                if placeXp > 0 then
                    summary.xp = summary.xp + placeXp
                end
            else
                summary.xp = summary.xp + math.floor(Config.XP.participation or 10)
            end

            local level = nil
            if Progress and Progress.AddXP and summary.xp > 0 then
                local _, _, newLevel = Progress.AddXP(src, summary.xp, 'event_reward')
                level = newLevel
            end
            summary.level = level
            paid[src] = summary

            Bridge.Logs.Log('events', L('log.reward'), ('%s - %s'):format(
                tostring(run.name), summary.text), {
                { name = L('common.place'), value = tostring(row.place) },
                { name = L('common.xp'), value = tostring(summary.xp) },
                { name = L('common.score'), value = tostring(row.score or 0) },
            }, 'yellow', src)
        end
    end
    return paid
end

--- Pay a standalone reward list (playtime, streak, level, season).
---@param src number
---@param list table
---@param reason string
---@param cap boolean|nil
---@return table summary
function Rewards.Give(src, list, reason, cap)
    local summary = Rewards.Grant(src, list, { applyCap = cap == true, reason = reason })
    if summary.xp > 0 and Progress and Progress.AddXP then
        local _, _, level = Progress.AddXP(src, summary.xp, reason)
        summary.level = level
    end
    if summary.money > 0 or summary.items > 0 or summary.xp > 0 then
        Bridge.Logs.Log('events', tostring(reason), summary.text, nil, 'green', src)
    end
    return summary
end
