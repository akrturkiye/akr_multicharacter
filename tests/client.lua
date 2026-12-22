-- Run with Lua 5.4 from the server-data folder. No GTA natives or live server required.
local root = 'resources/[AKR]/akr_multicharacter/'
local configuredLocale = arg and arg[1]
function GetConvar(name, fallback)
    assert(name == 'akr_locale' and fallback == 'en')
    return configuredLocale or fallback
end
package.path = root .. '?.lua;' .. package.path
function vec4(x,y,z,w) return {x=x,y=y,z=z,w=w} end
for _, module in ipairs({'config.client', 'data.nationalities'}) do
    package.loaded['@qbx_core.' .. module] = dofile('resources/[qbx]/qbx_core/' .. module:gsub('%.', '/') .. '.lua')
end

local events, nui, threads, outgoing = {}, {}, {}, {}
local focused, tutorial, visible, frozen, cam, ped, last, current
local calls, now = 0, 0
local invoking, mapMessage, mapFocused, denied, mapFailure
local mapEvents, mapNui = {}, {}
local mapThread, aspectCalls = nil, 0
local function noop() end
for name in ([[
    SetModelAsNoLongerNeeded SetEntityCoordsNoOffset SetEntityInvincible SetEntityCollision
    SetBlockingOfNonTemporaryEvents SetPedDefaultComponentVariation
    SetPedHeadBlendData HideHudAndRadarThisFrame DisableAllControlActions DrawLightWithRange
    RequestCollisionAtCoord DisplayRadar SetCamCoord PointCamAtCoord SetCamFov RenderScriptCams
    DoScreenFadeOut DoScreenFadeIn SetPlayerModel ShutdownLoadingScreen ShutdownLoadingScreenNui
    BeginScaleformMovieMethod ScaleformMovieMethodAddParamInt ScaleformMovieMethodAddParamFloat
    EndScaleformMovieMethod SetScaleformMovieAsNoLongerNeeded SetEntityCoords
]]):gmatch('%S+') do _G[name] = noop end

function GetInvokingResource() return invoking end
function CreateThread(fn) threads[#threads+1] = fn end
function Wait(n)
    now = now + n
    if n == 0 and coroutine.isyieldable() then coroutine.yield() end
end
function GetFrameTime() return 1 / 60 end
function GetAspectRatio() aspectCalls = aspectCalls + 1 return 1.6 end
function DrawRect() end
function DrawScaleformMovie(_, _, _, width, height)
    assert(width > 0 and height > 0)
end
function GetGameTimer() return now end
function NetworkIsSessionStarted() return true end
function NetworkIsInTutorialSession() return tutorial end
function NetworkStartSoloTutorialSession() tutorial = true end
function NetworkEndTutorialSession() tutorial = false end
function GetResourceState() return 'started' end
function PlayerPedId() return 1 end
function PlayerId() return 1 end
local previewVisible, previewModel, failed, heading
function SetEntityVisible(id, value)
    if id == 1 then visible = value else previewVisible = value end
end
function SetEntityHeading(_, degrees) heading = degrees end
function FreezeEntityPosition(id, value) if id == 1 then frozen = value end end
function CreateCam() cam = 4 return cam end
function DestroyCam(id) assert(id == cam) cam = nil end
function joaat(name) return name == 'mp_f_freemode_01' and 101 or 102 end
function IsModelInCdimage() return true end
function IsModelAPed() return true end
local peds, nextId = {}, 2
function CreatePed(_, model, _, _, _, _, networked)
    assert(not networked)
    if failed then return 0 end
    ped, previewModel = nextId, model
    nextId = nextId + 1
    peds[ped] = true
    return ped
end
function DoesEntityExist(id) return peds[id] end
function DeleteEntity(id)
    assert(peds[id])
    peds[id] = nil
    if id == ped then ped = nil end
end
function SetNuiFocus(value) focused = value end
function RegisterNUICallback(name, fn) nui[name] = fn end
function AddEventHandler(name, fn) events[name] = fn end
RegisterNetEvent = AddEventHandler
local menuLanguage, mapLanguage
function SendNUIMessage(data)
    if data.type == 'locale' then menuLanguage = data end
    last = data
end
function TriggerEvent(name) outgoing[#outgoing+1] = name end
local serverEvents = {}
function TriggerServerEvent(name) serverEvents[#serverEvents+1] = name end
function HasCollisionLoadedAroundEntity() return true end
function IsScreenFadedIn() return true end
LocalPlayer = {state = {}}
exports = {
    spawnmanager = {setAutoSpawn = function(_, value) assert(not value) end},
    qbx_core = {GetPlayerData = function() return {citizenid = current} end},
    ['illenium-appearance'] = {setPedAppearance = function(_, id) assert(id == ped) end}
}
lib = {requestModel = noop, requestScaleformMovie = function() if mapFailure then return nil end return 17 end, callback = {await = function(_, _, action, data)
    if action == 'list' then return {ok = true, characters = {{id = 'A', gender = 1}}} end
    if action == 'preview' then calls = calls + 1 return {ok = true, skin = 'saved'} end
    if action == 'delete' then return {ok = true, deleted = true} end
    if action == 'locations' then
        return {ok=true, markers={{key='last', x=2,y=3}, {key='property:7', x=4,y=5}}}
    end
    if action == 'play' then
        assert(data.id == 'A' and data.key == 'property:7')
        if denied then return {ok=false,error='destination'} end
        return {ok = true, resumeEditor = true, destination = {coords={x=4,y=5,z=6,w=0},propertyId=7}}
    end
    if action == 'create' then return {ok = true, created = true} end
    error(action)
end}}
local function call(name, data)
    local result
    if name == 'map' and data and not data.session then data.session = mapMessage.session end
    local handler = name == 'map' and mapNui[name] or nui[name]
    handler(data or {}, function(value) result = value end)
    return result
end

dofile(root .. 'tests/bridge.lua')('client', {
    RegisterNUICallback = function(name, fn) mapNui[name] = fn end,
    AddEventHandler = function(name, fn) mapEvents[name] = fn end,
    SendNUIMessage = function(data)
        if data.type == 'locale' then mapLanguage = data end
        mapMessage = data
    end,
    SetNuiFocus = function(value) mapFocused = value end,
    CreateThread = function(fn) mapThread = coroutine.wrap(fn) end,
    TriggerEvent = function(name, ...)
        if events[name] then
            invoking = 'akr_spawn'
            events[name](...)
            invoking = nil
        else
            TriggerEvent(name, ...)
        end
    end,
})
dofile(root .. 'client/main.lua')
threads[1]()
assert(focused and not visible and frozen and cam and tutorial)
assert(call('ready') and last.type == 'open')
local expectedLocale = (configuredLocale or ''):lower() == 'tr' and 'tr' or 'en'
assert(menuLanguage.locale == expectedLocale and last.ui == nil)
assert(type(menuLanguage.countries) == 'table' and last.countries == nil)
assert(menuLanguage.ui.create == (expectedLocale == 'tr' and 'Yeni karakter' or 'New character'))
assert(call('preview', {gender=0}) and previewVisible and not visible and previewModel == 102)
local first = ped
failed = true
assert(not call('preview', {gender=1}) and first == ped)
failed = false
assert(call('preview', {gender=1}) and previewModel == 101 and not peds[first])
local initial = require('@qbx_core.config.client').characters.locations[require('config').location].pedCoords.w
assert(not call('rotate', {angle='90'}) and not call('rotate', {angle=181}))
assert(call('rotate', {angle=-180,instant=true}) and heading == (initial - 180) % 360)
assert(call('rotate', {angle=30,instant=true}) and heading == (initial + 30) % 360)
local frame = coroutine.wrap(threads[2])
assert(call('rotate', {angle=0}))
frame()
assert((heading - initial) % 360 < 30 and (heading - initial) % 360 > 0)
for i = 1, 30 do frame() end
assert(heading == initial % 360)
assert(call('preview', {id = 'A'}) and ped)
local firstSavedPed = ped
assert(call('preview', {id = 'A'}) and calls == 1 and firstSavedPed == ped)
assert(not call('preview', {gender = 2}))
assert(not call('preview', 'invalid') and not call('rotate', 'invalid'))
assert(call('action', 'invalid').error == 'invalid')
assert(not call('preview', {id = 'B'}))
assert(call('rotate', {angle=45}))
assert(call('action', {action = 'play', id = 'B'}).error == 'invalid')
assert(call('action', {action = 'delete', id = 'A'}).ok and not ped and focused)
mapFailure = true
assert(call('action', {action='locations',id='A'}).ok and last.error == 'map' and focused)
mapFailure = false
assert(call('action', {action='locations',id='A'}).ok and mapMessage.type == 'open')
mapNui.ready({}, function(ok) assert(ok) end)
assert(mapLanguage.locale == expectedLocale and mapMessage.type == 'open' and mapMessage.ui == nil)
assert(mapLanguage.ui.title == (expectedLocale == 'tr' and 'Doğma yeri' or 'Spawn location'))
assert(not focused and mapFocused and last.type == 'close')
local firstSession = mapMessage.session
local initialAspectCalls = aspectCalls
for i = 1, 60 do mapThread() end
assert(aspectCalls - initialAspectCalls == 2)
assert(type(firstSession) == 'number')
assert(not call('map',{index=1.5}) and not call('map',{index='1'}))
assert(call('map',{index=2}) and not call('map',{index=3}))
mapNui.ready({}, function(ok) assert(ok) end)
assert(mapMessage.index == 2)
assert(call('map',{back=true}) and focused and not mapFocused and not outgoing[1] and last.selectedId == 'A')
assert(last.angle == 45)
assert(call('action', {action='locations',id='A'}).ok)
assert(mapMessage.session ~= firstSession and mapMessage.index == 1)
assert(not call('map', {session=firstSession,confirm=true,index=2}))
assert(not call('map', {session=firstSession,back=true}) and mapFocused)
assert(not call('map', {confirm=true,index=3}))
denied = true
assert(call('map',{confirm=true,index=2}) and last.error == 'destination' and focused and not mapFocused)
assert(not outgoing[1])
denied = false
assert(call('action', {action='locations',id='A'}).ok)
assert(call('map',{confirm=true,index=2}) and not mapFocused)
assert(not call('map',{confirm=true,index=2}))
assert(not focused and visible and not frozen and not cam and not ped and last.type == 'close')
assert(outgoing[1] == 'QBCore:Client:OnPlayerLoaded')
assert(serverEvents[1] == 'QBCore:Server:OnPlayerLoaded' and serverEvents[2] == 'qbx_properties:server:enterProperty')
current, LocalPlayer.state.isLoggedIn = 'A', true
mapEvents['QBCore:Client:OnPlayerLoaded']()
mapEvents['QBCore:Client:OnPlayerLoaded']()
assert(outgoing[2] == 'qb-clothes:client:CreateFirstCharacter' and #outgoing == 2)
LocalPlayer.state.isLoggedIn = false
events['qbx_core:client:playerLoggedOut']()
assert(focused and cam)
assert(call('action', {action = 'create'}).ok and not focused)
assert(outgoing[3] == 'apartments:client:setupSpawnUI' and #outgoing == 3)
events['qbx_core:client:playerLoggedOut']()
assert(call('preview', {id = 'A'}))
assert(call('action',{action='locations',id='A'}).ok and mapFocused)
mapEvents.onResourceStop('akr_spawn')
events.onResourceStop('akr_spawn')
assert(not mapFocused and focused and last.error == 'dependency')
events.onResourceStop(GetCurrentResourceName())
assert(not focused and not cam and not tutorial and not ped and visible and not frozen and not next(peds))
print('Client tests passed')
