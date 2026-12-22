-- FILE: config_server.lua
-- Baasha Studio — baasha_events — server only, never sent to a player.
-- Discord webhooks live here and only here.

ServerConfig = {}

ServerConfig.Webhooks = {
    announce = '',   -- an event went to notice
    results  = '',   -- results, weekly top 3, season winners
}

ServerConfig.Discord = {
    username = 'Baasha Events',
    avatar   = '',
    colour   = 16776960,        -- the embed stripe (Discord wants a decimal colour)
    queueDelay = 2000,          -- at most one request every 2 seconds
    weeklyDay = 1,              -- Monday (os.date('*t').wday == 2 on Monday, kept as a marker below)
    weeklyHour = 12,
}
