fx_version 'cerulean'
game 'gta5'

name 'akr_multicharacter'
author 'akrturkiye'
description 'Kartal Studio V | QBox karakter seçimi'
version '1.2.0'

shared_script '@ox_lib/init.lua'
server_scripts { '@oxmysql/lib/MySQL.lua', 'server/main.lua' }
client_script 'client/main.lua'

ui_page 'web/index.html'
files {
    'language.lua', 'locales/*.json',
    'web/index.html', 'web/style.css', 'web/pickers.js', 'web/app.js', 'config.lua', 'logo.png',
    'web/barlow.woff2', 'web/barlow-ext.woff2', 'web/Barlow-OFL.txt'
}

dependencies {
    '/onesync', 'ox_lib', 'oxmysql', 'spawnmanager', 'qbx_core',
    'ox_inventory', 'qbx_idcard', 'akr_spawn', 'qbx_properties', 'illenium-appearance'
}
