-- Run with Lua 5.4 from the server-data folder. No GTA natives or live server required.
local root = 'resources/[AKR]/akr_multicharacter/'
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
local function noop() end
for name in ([[
    SetModelAsNoLongerNeeded SetEntityCoordsNoOffset SetEntityInvincible SetEntityCollision
    SetBlockingOfNonTemporaryEvents SetPedDefaultComponentVariation SetEntityHeading
    RequestCollisionAtCoord DisplayRadar SetCamCoord PointCamAtCoord SetCamFov RenderScriptCams
    DoScreenFadeOut DoScreenFadeIn SetPlayerModel ShutdownLoadingScreen ShutdownLoadingScreenNui
    GetInvokingResource
    BeginScaleformMovieMethod ScaleformMovieMethodAddParamInt ScaleformMovieMethodAddParamFloat
    EndScaleformMovieMethod SetScaleformMovieAsNoLongerNeeded SetEntityCoords
]]):gmatch('%S+') do _G[name] = noop end

function GetInvokingResource() return invoking end
function CreateThread(fn) threads[#threads+1] = fn end
function Wait(n) now = now + n end
function GetGameTimer() return now end
function NetworkIsSessionStarted() return true end
function NetworkIsInTutorialSession() return tutorial end
function NetworkStartSoloTutorialSession() tutorial = true end
function NetworkEndTutorialSession() tutorial = false end
function GetResourceState() return 'started' end
function GetCurrentResourceName() return 'akr_multicharacter' end
function PlayerPedId() return 1 end
function PlayerId() return 1 end
function SetEntityVisible(_, value) visible = value end
function FreezeEntityPosition(id, value) if id == 1 then frozen = value end end
function CreateCam() cam = 4 return cam end
function DestroyCam(id) assert(id == cam) cam = nil end
function joaat(name) return #name end
function IsModelInCdimage() return true end
function IsModelAPed() return true end
function CreatePed(_, _, _, _, _, _, networked) assert(not networked) ped = 2 return ped end
function DoesEntityExist(id) return id == ped end
function DeleteEntity(id) assert(id == ped) ped = nil end
function SetNuiFocus(value) focused = value end
function RegisterNUICallback(name, fn) nui[name] = fn end
function AddEventHandler(name, fn) events[name] = fn end
RegisterNetEvent = AddEventHandler
function SendNUIMessage(data) last = data end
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
json = {decode = function() return {model = 'mp_f_freemode_01'} end}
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
    local handler = name == 'map' and mapNui[name] or nui[name]
    handler(data or {}, function(value) result = value end)
    return result
end

dofile(root .. 'tests/bridge.lua')('client', {
    RegisterNUICallback = function(name, fn) mapNui[name] = fn end,
    AddEventHandler = function(name, fn) mapEvents[name] = fn end,
    SendNUIMessage = function(data) mapMessage = data end,
    SetNuiFocus = function(value) mapFocused = value end,
    CreateThread = function(fn) assert(type(fn) == 'function') end,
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
assert(call('preview', {id = 'A'}) and ped)
assert(call('preview', {id = 'A'}) and calls == 1)
assert(not call('preview', {id = 'B'}))
assert(call('rotate', {left = true}))
assert(call('action', {action = 'play', id = 'B'}).error == 'invalid')
assert(call('action', {action = 'delete', id = 'A'}).ok and not ped and focused)
mapFailure = true
assert(call('action', {action='locations',id='A'}).ok and last.error == 'map' and focused)
mapFailure = false
assert(call('action', {action='locations',id='A'}).ok and mapMessage.type == 'open')
assert(not focused and mapFocused and last.type == 'close')
assert(call('map',{index=2}) and not call('map',{index=3}))
assert(call('map',{back=true}) and focused and not mapFocused and not outgoing[1] and last.selectedId == 'A')
assert(call('action', {action='locations',id='A'}).ok)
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
assert(not focused and not cam and not tutorial and not ped and visible and not frozen)
print('Client tests passed')
