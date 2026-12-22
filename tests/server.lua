-- Run with Lua 5.4 from the server-data directory, without a live database.
local root = 'resources/[AKR]/akr_multicharacter/'
local configuredLocale = arg and arg[1]
function GetConvar(name, fallback)
    assert(name == 'akr_locale' and fallback == 'en')
    return configuredLocale or fallback
end
package.path = root .. '?.lua;' .. package.path
function vec4(x, y, z, w) return {x=x, y=y, z=z, w=w} end
local spawnConfig = dofile('resources/[AKR]/akr_spawn/config.lua')
for _, module in ipairs({'config.client', 'config.server', 'config.shared', 'data.nationalities'}) do
    package.loaded['@qbx_core.' .. module] = dofile('resources/[qbx]/qbx_core/' .. module:gsub('%.', '/') .. '.lua')
end
local identity = require 'server.identity'
local validate = identity.validate
assert(identity.maxBirthdate({year = 2028, month = 2, day = 29}) == '2010-02-28')
local realDate = os.date
os.date = function() return {year = 2026, month = 12, day = 21} end
local data = {
    firstname = 'İlker', lastname = "O'Connor", gender = 0, birthdate = '2000-02-29',
    nationality = 'Turkish', cid = 99, money = 500000, metadata = { admin = true },
}
local info = assert(validate(data))
data.birthdate = '2008-12-21'
assert(validate(data))
data.birthdate = '2008-12-22'
assert(not validate(data))
data.birthdate = '2000-02-29'
os.date = realDate
assert(info.firstname == 'İlker' and info.lastname == "O'Connor")
assert(not info.money and not info.cid and not info.metadata)
local function reject(key, values)
    local old = data[key]
    for _, value in ipairs(values) do
        data[key] = value
        assert(not validate(data), key .. ' accepted ' .. tostring(value))
    end
    data[key] = old
end
reject('birthdate', {'1900-02-29', '2005-02-29', '2004-04-31', '2001-13-01', '2005-00-00', '2006-12-32', '2099-01-01', true})
reject('firstname', {'', '  ', 'Ka--ya', 'A4', 'Ali<script>', 'A\255', {}, ('a'):rep(51)})
reject('gender', {2, 0.2, '0', false})
reject('nationality', {'', 'invalid', true, {}})
assert(not validate(nil))

local core, inventory = {}, {}
local request, dropped, online, nested, failQuery
local now, items, deletes = 0, 0, 0
local houseQueries, playerQueries, onLogin = 0, 0, nil
local rows = {{cid = 1}, {cid = 3}}
local owner = { citizenid = 'OWN', charinfo = data, money = {cash = 10}, job = {label = 'Test'}, position = {x=1,y=2,z=3} }
local property = {id = 7, owner = 'OWN', property_name = 'Home', coords = {x=40,y=42,z=8}}
local houses = {property}
local limits = require '@qbx_core.config.server'.characters
limits.defaultNumberOfCharacters = 3
limits.playersNumberOfCharacters['license:test'] = 5
limits.playersNumberOfCharacters['license2:test'] = 3
exports = {qbx_core = core, ox_inventory = inventory, qbx_idcard = {GetMetaLicense = function() return {} end}}
function GetGameTimer() return now end
function GetPlayerName() return 'test' end
function GetResourceState() return 'started' end
function GetPlayerIdentifierByType(src, kind)
    if src == 3 then return end
    if src == 2 and kind == 'license2' then return end
    return kind .. ':test'
end
local events, timers, state = {}, {}, {}
function state:set(key, value, replicated) assert(not replicated) self[key] = value end
function Player() return {state=state} end
function AddEventHandler(event, fn)
    local earlier = events[event]
    events[event] = function(...) if earlier then earlier(...) end fn(...) end
    if event == 'playerDropped' then dropped = events[event] end
end
RegisterNetEvent = AddEventHandler
local complete, loginFailed
function SetTimeout(_, fn) timers[#timers+1] = fn end
promise = {new = function() return { resolve = function(self, ok) self.value = ok end } end}
Citizen = {Await = function(p)
    assert(p.value == nil)
    events['qbx_core:server:characterDeleted']('OTHER')
    assert(p.value == nil)
    if complete then events['qbx_core:server:characterDeleted']('OWN') end
    timers[#timers]()
    return p.value
end}
lib = {callback = {register = function(_, fn) request = fn end}}
function core:GetPlayer() return online end
function core:GetPlayerByCitizenId() return nil end
function core:Login(_, id, payload)
    assert(state.inApartment == true)
    if loginFailed then return false end
    if payload then
        assert(payload.charinfo.cid == 2 and not payload.money and not payload.charinfo.money)
    else
        assert(id == 'OWN')
    end
    online = {PlayerData = { citizenid = id or 'NEW', metadata={currentPropertyId=owner.lastProperty} }}
    if onLogin then onLogin() end
    return true
end
function core:SetMetadata(_, key, value) online.PlayerData.metadata[key] = value end
function core:DeleteCharacter(id)
    assert(id == 'OWN')
    deletes = deletes + 1
end
function inventory:GetInventory() return { owner = 'NEW' } end
function inventory:AddItem() items = items + 1 return true end
MySQL = {
    query = {await = function(sql, args)
        if sql:find('FROM properties') then
            houseQueries = houseQueries + 1
            if sql:find('WHERE id = ?', 1, true) then
                assert(args[2] == 'OWN' and args[4] == 'OWN')
                if args[1] ~= property.id then return {} end
                if property.owner ~= args[2] and args[3] ~= property.id then return {} end
            else
                assert(args[1] == 'OWN' and args[3] == 'OWN')
            end
            return houses
        end
        assert(args[2] == 'license:test')
        if failQuery then error('expected database failure') end
        if sql:find('SELECT cid') then
            if nested then nested() end
            return rows
        end
        return {owner}
    end},
    single = {await = function(sql, args)
        playerQueries = playerQueries + 1
        assert(args[3] == 'license:test' and sql:find('license IN', 1, true))
        if args[1] ~= 'OWN' then return end
        if sql:find('SELECT s.skin', 1, true) then return {skin = 'stored'} end
        return owner
    end},
}
dofile(root .. 'tests/bridge.lua')('server')
assert(exports.akr_spawn:GetLocations(3,'OWN').error == 'license')
assert(exports.akr_spawn:ResolveDestination(1,'OWN',{}).error == 'destination')
dofile(root .. 'server/main.lua')
local function call(action, payload)
    now = now + 3000
    return request(1, action, payload)
end
assert(call('play', {id='OWN', key='point:999'}).error == 'destination')
assert(call('play', {id='OWN', key='property:0'}).error == 'destination')
assert(call('delete', {id='OWN', confirmation={}}).error == 'confirm')
assert(call('delete', {id='OWN', confirmation=('x'):rep(405)}).error == 'confirm')
assert(call('delete', {id='OWN', confirmation=('a'):rep(102)}).error == 'confirm')
assert(call('play', {id='OWN', key='property:2147483648'}).error == 'destination')
assert(call('play', {id='OWN', key={}}).error == 'destination')
assert(call('delete', {id='OWN', confirmation='\255'}).error == 'confirm')
assert(call('preview', {id='\255'}).error == 'invalid')
assert(playerQueries == 0 and deletes == 0)
assert(request(3, 'list').error == 'license')
assert(request(2, 'list').limit == 5)
local list = call('list')
assert(list.limit == 3 and list.characters[1].cash == 10 and not list.characters[1].charinfo)
assert(request(1, 'list').error == 'slow')
assert(call('preview', {id = 'OWN'}).skin == 'stored')
assert(not call('preview', {id = 'OTHER'}).skin)
assert(call('play', {id = 'OTHER', key='last'}).error == 'missing')
assert(call('locations', {id = 'OTHER'}).error == 'missing')
assert(call('delete', {id = 'OTHER', confirmation = 'İlker O\'Connor'}).error == 'missing')
assert(call('delete', {id = 'OWN', confirmation = 'wrong'}).error == 'confirm' and deletes == 0)
local settings = require '@qbx_core.config.client'.characters
settings.enableDeleteButton = false
assert(call('delete', {id = 'OWN', confirmation = "İlker O'Connor"}).error == 'disabled' and deletes == 0)
settings.enableDeleteButton = true
assert(call('delete', {id = 'OWN', confirmation = "İlker O'Connor"}).error == 'delete')
complete = true
assert(call('delete', {id = 'OWN', confirmation = "İlker O'Connor"}).deleted and deletes == 2)
owner.noSkin = 0
assert(exports.akr_spawn:ResolveDestination(1,'OWN','point:1').ok)
assert(exports.akr_spawn:ResolveDestination(1,'OWN','last').ok)
assert(houseQueries == 0)
assert(exports.akr_spawn:ResolveDestination(1,'OWN','property:7').destination.coords.x == 40)
assert(exports.akr_spawn:ResolveDestination(1,'OWN','property:8').error == 'destination')
owner.lastProperty = 7
assert(exports.akr_spawn:ResolveDestination(1,'OWN','last').destination.propertyId == 7)
houses = {}
assert(exports.akr_spawn:ResolveDestination(1,'OWN','last').error == 'destination')
houses, owner.lastProperty = {property}, nil
assert(exports.akr_spawn:ResolveDestination(1,'OWN','default').error == 'destination')
owner.noSkin = 1
local locations = call('locations', {id='OWN'}).markers
assert(locations[1].label == ((configuredLocale or ''):lower() == 'tr' and 'Son konum' or 'Last location'))
assert(locations[1].key == 'last' and locations[2].key == 'point:1' and locations[#locations].key == 'property:7')
assert(not online and not state.inApartment)
owner.lastProperty = 7
assert(call('locations', {id='OWN'}).markers[1].x == 40)
property.owner = 'OTHER'
local guest = exports.akr_spawn:ResolveDestination(1,'OWN','last')
assert(guest.destination.propertyId == 7 and not guest.resumeEditor)
assert(exports.akr_spawn:ResolveDestination(1,'OWN','property:7').error == 'destination')
property.owner = 'OWN'
houses = {}
assert(call('locations', {id='OWN'}).markers[1].key == 'point:1')
assert(call('play', {id='OWN',key='last'}).error == 'destination')
assert(call('play', {id='OWN',key='property:7'}).error == 'destination')
assert(call('play', {id='OWN',key='point:999'}).error == 'destination')
assert(not online)
houses = {property}
onLogin = function()
    source = 1
    events['QBCore:Server:OnPlayerLoaded']()
    assert(state.inApartment)
end
local result = call('play', {id = 'OWN', key='property:7', coords={x=9999}})
onLogin = nil
assert(result.resumeEditor and items == 0 and result.destination.coords.x == 40)
source = 1
events['QBCore:Server:OnPlayerLoaded']()
assert(state.inApartment == nil and online.PlayerData.metadata.currentPropertyId == 7)
assert(call('create', data).error == 'active')
online = nil
loginFailed = true
assert(call('play', {id='OWN',key='point:1'}).error == 'login' and state.inApartment == nil)
loginFailed = false
local street = call('play', {id='OWN',key='point:1',coords={x=9999}})
assert(street.destination.coords.x == spawnConfig.spawns[1].coords.x)
events['QBCore:Server:OnPlayerLoaded']()
assert(online.PlayerData.metadata.currentPropertyId == nil and state.inApartment == nil)
online = nil
rows[3] = {cid = 2}
assert(call('create', data).error == 'full')
rows[3] = nil
failQuery = true
assert(call('create', data).error == 'server')
failQuery = false
nested = function()
    assert(request(2, 'create', data).error == 'busy')
    source = 1
    dropped()
end
assert(call('create', data).error == 'license' and not online)
nested = nil
-- A disconnect during Login must not grant items to a reused source.
onLogin = function()
    source = 1
    dropped()
end
assert(call('create', data).error == 'license' and items == 0)
online, onLogin, state.inApartment = nil, nil, nil
local starters = require('@qbx_core.config.shared').starterItems
local metadata = starters[1].metadata
starters[1].metadata = function()
    online.PlayerData.citizenid = 'CHANGED'
end
assert(call('create', data).error == 'login' and items == 0)
events['QBCore:Server:OnPlayerUnload'](1)
starters[1].metadata = metadata
online = nil
assert(call('create', data).created and items == #require('@qbx_core.config.shared').starterItems)
assert(state.inApartment)
events['QBCore:Server:OnPlayerUnload'](1)
assert(state.inApartment == nil)
assert(call('create', data).error == 'active')
print('Server tests passed')
