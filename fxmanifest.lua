fx_version 'cerulean'
game 'gta5'

name 'akr_multicharacter'
author 'Bigrise Technologies'
description 'Kartal Studio V | QBox karakter seçimi'
version '1.1.0'

shared_script '@ox_lib/init.lua'
server_scripts { '@oxmysql/lib/MySQL.lua', 'server/main.lua' }
client_script 'client/main.lua'

ui_page 'web/index.html'
files { 'web/index.html', 'web/style.css', 'web/countries.js', 'web/app.js', 'config.lua', 'logo.png' }

dependencies {
    '/onesync', 'ox_lib', 'oxmysql', 'spawnmanager', 'qbx_core',
    'ox_inventory', 'qbx_idcard', 'akr_spawn', 'qbx_properties', 'illenium-appearance'
}
