-- FILE: fxmanifest.lua
-- Baasha Studio — baasha_events — a free events, rewards and playtime system.
-- Works on QBCore, Qbox and ESX because every framework call goes through baasha_bridge.

fx_version 'cerulean'
game 'gta5'
lua54 'yes'

author 'Baasha Studio'
description 'Free events, rewards, missions, levels and playtime for QBCore, Qbox and ESX.'
version '1.0.0'

shared_scripts {
    '@ox_lib/init.lua',
    '@baasha_bridge/init.lua',
    'config.lua',
    'config_types.lua',
    'locales/*.lua',
    'shared/*.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'config_server.lua',
    'server/*.lua',
    'server/types/*.lua',
}

client_scripts {
    '@baasha_theme/apply.lua',
    'client/*.lua',
    'client/types/*.lua',
}

ui_page 'html/index.html'

files {
    'html/**',
}

dependencies {
    'baasha_bridge',
    'oxmysql',
    'ox_lib',
}
