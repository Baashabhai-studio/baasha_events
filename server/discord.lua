-- FILE: server/discord.lua
-- Baasha Studio — baasha_events — Discord embeds, queued and sent at most one request every 2 seconds.

Discord = {
    queue = {},
    started = false,
}

local function webhook(kind)
    local hooks = type(ServerConfig) == 'table' and ServerConfig.Webhooks or {}
    local url = nil
    if kind == 'announce' then
        url = hooks.announce
    elseif kind == 'results' then
        url = hooks.results
    end
    if type(url) ~= 'string' or url == '' then return nil end
    return url
end

--- Add one embed request to the queue.
---@param kind string 'announce' | 'results'
---@param embed table
---@return boolean
function Discord.Queue(kind, embed)
    if kind == 'announce' and Runs.Setting('discordAnnounce') == false then return false end
    if kind == 'results' and Runs.Setting('discordResults') == false then return false end
    local url = webhook(kind)
    if not url then return false end
    Discord.queue[#Discord.queue + 1] = {
        url = url,
        body = BE.Json({
            username = (ServerConfig.Discord and ServerConfig.Discord.username) or 'Baasha Events',
            avatar_url = (ServerConfig.Discord and ServerConfig.Discord.avatar) or nil,
            embeds = { embed },
        }),
    }
    return true
end

local function sendNow(url, body)
    PerformHttpRequest(url, function(status, response, headers)
        if status and status >= 400 then
            BE.Debug(('discord answered %s: %s'):format(tostring(status), tostring(response)))
        end
    end, 'POST', body, { ['Content-Type'] = 'application/json' })
end

--- The embed colour (decimal), from the server config.
---@return number
local function colour()
    local value = tonumber(ServerConfig.Discord and ServerConfig.Discord.colour) or 16776960
    return math.floor(value)
end

--- Announce that an event went to the notice phase.
---@param run table
function Discord.AnnounceNotice(run)
    if not run or run.test then return end
    local players = Runs.PlayerCount(run)
    Discord.Queue('announce', {
        title = L('discord.announce'),
        description = ('**%s** — %s'):format(tostring(run.name), L('type.' .. run.typeId .. '.line')),
        colour = colour(),
        fields = {
            { name = L('admin.difficulty'), value = L('difficulty.' .. tostring(run.difficulty)), inline = true },
            { name = L('admin.min_players'), value = tostring(run.settings.minPlayers or 1), inline = true },
            { name = L('admin.max_players'), value = tostring(run.settings.maxPlayers or 16), inline = true },
            { name = L('common.reward'), value = Runs.RewardLine(run), inline = false },
            { name = L('panel.starts_in'), value = BE.FormatTime(math.max(0, (run.startsAt or os.time()) - os.time())),
                inline = true },
            { name = L('common.players'), value = tostring(players), inline = true },
        },
        footer = { text = L('panel.title') },
        timestamp = os.date('!%Y-%m-%dT%H:%M:%SZ'),
    })
end

--- Announce that a run started (a second embed, only when configured).
---@param run table
function Discord.AnnounceStarted(run)
    if not run or run.test then return end
    Discord.Queue('announce', {
        title = L('admin.started'),
        description = ('**%s** — %d %s'):format(tostring(run.name), Runs.PlayerCount(run), L('common.players')),
        colour = colour(),
        timestamp = os.date('!%Y-%m-%dT%H:%M:%SZ'),
    })
end

--- The results embed with the top 3.
---@param run table
---@param results table
function Discord.Results(run, results)
    if not run or run.test then return false end
    local lines = {}
    for index = 1, math.min(3, #results) do
        local row = results[index]
        local detail = ''
        if (tonumber(row.timeMs) or 0) > 0 then
            detail = ' — ' .. BE.FormatTime(row.timeMs / 1000.0)
        elseif (tonumber(row.score) or 0) > 0 then
            detail = ' — ' .. tostring(row.score) .. ' ' .. L('common.score')
        end
        lines[#lines + 1] = ('**%s** %s%s'):format(BE.Ordinal(index), tostring(row.name), detail)
    end
    if #lines == 0 then lines[1] = L('discord.none') end

    return Discord.Queue('results', {
        title = L('discord.results'),
        description = ('**%s** (%s)\n%s'):format(tostring(run.name), L('difficulty.' .. tostring(run.difficulty)),
            table.concat(lines, '\n')),
        colour = colour(),
        fields = {
            { name = L('common.players'), value = tostring(#results), inline = true },
            { name = L('common.time'), value = BE.FormatTime((run.endsMs or 0) > 0
                and ((GetGameTimer() - (run.startedMs or 0)) / 1000.0) or 0), inline = true },
        },
        footer = { text = L('panel.title') },
        timestamp = os.date('!%Y-%m-%dT%H:%M:%SZ'),
    })
end

--- The season winners embed.
---@param number number
---@param winners table
function Discord.SeasonWinners(number, winners)
    local lines = {}
    for index = 1, #winners do
        lines[#lines + 1] = ('**%s** %s — %s %s'):format(BE.Ordinal(index), tostring(winners[index].name),
            BE.Comma(winners[index].points or 0), L('panel.season_points'))
    end
    if #lines == 0 then lines[1] = L('discord.none') end
    Discord.Queue('results', {
        title = L('discord.season'),
        description = L('season.title', { number = number }) .. '\n' .. table.concat(lines, '\n'),
        colour = colour(),
        timestamp = os.date('!%Y-%m-%dT%H:%M:%SZ'),
    })
end

--- The weekly top 3 (called every Monday at 12:00 server time).
function Discord.Weekly()
    local rows = DB.ResultsBoard('week')
    local byLicense = {}
    local order = {}
    for index = 1, #rows do
        local row = rows[index]
        local license = tostring(row.license or '')
        if license ~= '' then
            local entry = byLicense[license]
            if not entry then
                entry = { name = tostring(row.char_name or 'Unknown'), points = 0, entries = 0 }
                byLicense[license] = entry
                order[#order + 1] = entry
            end
            entry.points = entry.points + (tonumber(row.points) or 0)
            entry.entries = entry.entries + (tonumber(row.entries) or 0)
        end
    end
    table.sort(order, function(a, b)
        if a.points ~= b.points then return a.points > b.points end
        return a.entries > b.entries
    end)

    local lines = {}
    for index = 1, math.min(3, #order) do
        lines[#lines + 1] = ('**%s** %s — %s %s'):format(BE.Ordinal(index), order[index].name,
            BE.Comma(order[index].points), L('panel.season_points'))
    end
    if #lines == 0 then lines[1] = L('discord.none') end

    Discord.Queue('results', {
        title = L('discord.weekly'),
        description = table.concat(lines, '\n'),
        colour = colour(),
        timestamp = os.date('!%Y-%m-%dT%H:%M:%SZ'),
    })
end

--- One request every 2 seconds.
function Discord.Boot()
    if Discord.started then return end
    Discord.started = true

    CreateThread(function()
        while true do
            Wait((ServerConfig.Discord and ServerConfig.Discord.queueDelay) or 2000)
            local item = table.remove(Discord.queue, 1)
            if item then
                local ok, err = pcall(sendNow, item.url, item.body)
                if not ok then BE.Debug('discord send failed: ' .. tostring(err)) end
            end
        end
    end)

    -- the weekly summary, Monday 12:00 server time, once per week
    CreateThread(function()
        while true do
            Wait(60000)
            local now = os.date('*t')
            if (tonumber(now.wday) or 0) == 2 and (tonumber(now.hour) or 0) >= 12 then
                local today = BE.Day()
                if DB.SettingsGet('lastWeekly', '') ~= today then
                    DB.SettingsSet('lastWeekly', today)
                    local ok, err = pcall(Discord.Weekly)
                    if not ok then BE.Debug('weekly failed: ' .. tostring(err)) end
                end
            end
        end
    end)
end
