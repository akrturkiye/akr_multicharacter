local settings = require '@qbx_core.config.client'.characters
if not settings.useExternalCharacters then return end
local config = require 'config'
local language = require 'language'
local spawn = exports.akr_spawn
local choosing
local location = settings.locations[config.location].pedCoords
local countries = settings.limitNationalities and require '@qbx_core.data.nationalities' or {}
local active, busy = false, false
local camera, preview, lastMessage
local previewKey
local characters, skins = {}, {}
local revision, rotation, targetRotation = 0, 0.0, 0.0
local male, female = joaat('mp_m_freemode_01'), joaat('mp_f_freemode_01')

local function send(message)
    lastMessage = message
    SendNUIMessage(message)
end

RegisterNUICallback('ready', function(_, cb)
    -- Send the dictionary once per NUI load, before replaying any pending screen.
    SendNUIMessage({type = 'locale', locale = language.code, ui = language.ui, brand = config.brand, countries = countries})
    cb(true)
    if active and lastMessage and not choosing then SendNUIMessage(lastMessage) end
end)

local function request(action, data)
    local ok, result = pcall(lib.callback.await, 'akr_multicharacter:request', false, action, data)
    if ok and type(result) == 'table' then return result end
    return { ok = false, error = 'server' }
end

local function removePreview()
    if preview and DoesEntityExist(preview) then DeleteEntity(preview) end
    preview, previewKey = nil, nil
end

local function skinFor(id)
    if not id then return end
    if skins[id] ~= nil then return skins[id] end
    local cache = skins
    local response = request('preview', {id = id})
    if not response.ok or cache ~= skins or not characters[id] then return end
    local skin = response.skin
    if type(skin) == 'string' then
        local ok, decoded = pcall(json.decode, skin)
        skin = ok and decoded
    end
    skins[id] = type(skin) == 'table' and skin or false
    return skins[id]
end

local function showPreview(id, gender)
    revision = revision + 1
    local ticket = revision
    -- Character ids are strings and new-character gender values are numbers.
    local key = id or gender
    if previewKey == key and preview and DoesEntityExist(preview) then return true end
    if id and skins[id] == nil then Wait(180) end
    if revision ~= ticket then return end
    local skin = skinFor(id)
    if revision ~= ticket then return end
    if id and skin == nil then return false end
    local fallback = gender == 1 and female or male
    local model = skin and skin.model or fallback
    if type(model) == 'string' then model = joaat(model) end
    if type(model) ~= 'number' or not IsModelInCdimage(model) or not IsModelAPed(model) then
        model, skin = fallback, nil
    end
    local loaded, err = pcall(lib.requestModel, model, config.modelTimeout)
    if not loaded and model ~= fallback and revision == ticket then
        model, skin = fallback, nil
        loaded, err = pcall(lib.requestModel, model, config.modelTimeout)
    end
    if not loaded then
        print('[akr_multicharacter] ' .. language.log.model .. ' / ' .. tostring(err))
        return false
    end
    if revision ~= ticket then
        SetModelAsNoLongerNeeded(model)
        return
    end

    local ped = CreatePed(4, model, location.x, location.y, location.z, (location.w + rotation) % 360.0, false, false)
    SetModelAsNoLongerNeeded(model)
    if ped == 0 or not DoesEntityExist(ped) then
        print(('[akr_multicharacter] %s / %s'):format(language.log.createPreview, model))
        return false
    end
    removePreview()
    preview = ped
    SetEntityCoordsNoOffset(ped, location.x, location.y, location.z, false, false, false)
    FreezeEntityPosition(ped, true)
    SetEntityInvincible(ped, true)
    SetEntityCollision(ped, false, false)
    SetBlockingOfNonTemporaryEvents(ped, true)
    SetPedDefaultComponentVariation(ped)
    -- Match the initial freemode face used by illenium-appearance until a skin exists.
    if not skin or not skin.headBlend then
        if model == male then
            SetPedHeadBlendData(ped, 0, 0, 0, 0, 0, 0, 0.0, 0.0, 0.0, false)
        elseif model == female then
            SetPedHeadBlendData(ped, 45, 21, 0, 20, 15, 0, 0.3, 0.1, 0.0, false)
        end
    end
    SetEntityVisible(ped, true, false)
    if skin then
        local ok, err = pcall(function() exports['illenium-appearance']:setPedAppearance(ped, skin) end)
        if not ok then
            print('[akr_multicharacter] ' .. language.log.preview .. ' / ' .. tostring(err))
            return false
        end
    end
    if revision ~= ticket then return false end
    previewKey = key
    return true
end

RegisterNUICallback('preview', function(data, cb)
    if type(data) ~= 'table' or not active or busy or choosing then return cb(false) end
    local entry = characters[data.id]
    if data.id ~= nil and not entry then return cb(false) end
    if not entry and data.gender ~= 0 and data.gender ~= 1 then return cb(false) end
    local ok, shown = pcall(showPreview, data.id, entry and entry.gender or data.gender)
    if not ok then print('[akr_multicharacter] ' .. language.log.preview .. ' / ' .. tostring(shown)) end
    cb(ok and shown == true)
end)

RegisterNUICallback('rotate', function(data, cb)
    local angle = type(data) == 'table' and data.angle
    if not active or choosing or type(angle) ~= 'number' or not (angle >= -180 and angle <= 180) then
        return cb(false)
    end
    targetRotation = angle
    if data.instant == true or not preview then
        rotation = angle
        if preview then SetEntityHeading(preview, (location.w + rotation) % 360.0) end
    end
    cb(true)
end)

local function scene()
    local pos = location
    local h = math.rad(pos.w)
    local x = pos.x - math.sin(h) * config.cameraDistance
    local y = pos.y + math.cos(h) * config.cameraDistance
    RequestCollisionAtCoord(pos.x, pos.y, pos.z)
    local ped = PlayerPedId()
    SetEntityVisible(ped, false, false)
    SetEntityInvincible(ped, true)
    FreezeEntityPosition(ped, true)
    SetEntityCoordsNoOffset(ped, pos.x, pos.y, pos.z, false, false, false)
    DisplayRadar(false)

    local sceneCamera = CreateCam('DEFAULT_SCRIPTED_CAMERA', true)
    camera = sceneCamera
    SetCamCoord(camera, x, y, pos.z + 0.42)
    -- Frame the ped above the dial at 65.5% of the viewport (69% on narrow screens).
    local aspect = GetAspectRatio(false)
    local offset = aspect <= 1.25 and 0.19 or 0.155
    local shift = 2 * offset * aspect * config.cameraDistance * math.tan(math.rad(config.cameraFov / 2))
    PointCamAtCoord(camera, pos.x + math.cos(h) * shift, pos.y + math.sin(h) * shift, pos.z - 0.22)
    SetCamFov(camera, config.cameraFov)
    RenderScriptCams(true, false, 0, true, true)
    CreateThread(function()
        while camera == sceneCamera and active do
            HideHudAndRadarThisFrame()
            DisableAllControlActions(0)
            if not choosing then
                DrawLightWithRange(x, y, pos.z + 1.25, 255, 236, 212, 5.5, 2.2)
                if preview and rotation ~= targetRotation then
                    local delta = targetRotation - rotation
                    rotation = math.abs(delta) < 0.12 and targetRotation or rotation + delta * (1 - math.exp(-17 * GetFrameTime()))
                    SetEntityHeading(preview, (pos.w + rotation) % 360.0)
                end
            end
            Wait(0)
        end
    end)
end

local function close()
    choosing = nil
    active, busy, lastMessage = false, false, nil
    revision = revision + 1
    characters, skins, rotation, targetRotation = {}, {}, 0.0, 0.0
    SendNUIMessage({type = 'close'})
    SetNuiFocus(false, false)
    removePreview()
    if camera then
        RenderScriptCams(false, false, 0, true, true)
        DestroyCam(camera, false)
        camera = nil
    end
    local ped = PlayerPedId()
    SetEntityVisible(ped, true, false)
    SetEntityInvincible(ped, false)
    FreezeEntityPosition(ped, false)
    DisplayRadar(true)
end

local function refresh(response)
    response = response or request('list')
    if response.error == 'slow' then
        Wait(850)
        response = request('list')
    end
    if not active then return end
    busy = false
    if not response.ok then
        send({ type = 'error', error = response.error })
        return
    end
    characters = {}
    for _, entry in ipairs(response.characters) do characters[entry.id] = entry end
    response.type = 'open'
    response.angle = targetRotation
    send(response)
end

local function restoreCharacters(reason)
    if not active or not choosing then return end
    local id = choosing
    choosing, busy = nil, false
    SetNuiFocus(true, true)
    lastMessage.selectedId = id
    lastMessage.angle = targetRotation
    lastMessage.error = reason
    SendNUIMessage(lastMessage)
end

local function finishLogin(result, id)
    DoScreenFadeOut(300)
    Wait(350)
    close()
    spawn:Spawn(result, id)
end

AddEventHandler('akr_spawn:client:cancelled', function()
    if GetInvokingResource() == 'akr_spawn' and not busy then restoreCharacters() end
end)

AddEventHandler('akr_spawn:client:selected', function(key)
    if GetInvokingResource() ~= 'akr_spawn' or not active or busy or not choosing then return end
    busy = true
    local id = choosing
    local result = request('play', {id = id, key = key})
    if not active or choosing ~= id then return end
    if not result.ok then
        spawn:CloseSelector()
        restoreCharacters(result.error)
        return
    end
    finishLogin(result, id)
end)

RegisterNUICallback('action', function(data, cb)
    local action = type(data) == 'table' and data.action
    if not active or busy or choosing then return cb({ error = 'busy' }) end
    if action == 'retry' then
        busy = true
        cb({ok = true})
        refresh()
        return
    end
    if action ~= 'create' and not ((action == 'locations' or action == 'delete') and characters[data.id]) then
        return cb({error = 'invalid'})
    end
    if action ~= 'delete' and (GetResourceState('akr_spawn') ~= 'started' or GetResourceState('qbx_properties') ~= 'started'
        or GetResourceState('illenium-appearance') ~= 'started') then
        return cb({error = 'dependency'})
    end
    busy = true
    local response = request(action, data)
    if not active then return cb({error = 'invalid'}) end
    if not response.ok then
        busy = false
        return cb(response)
    end
    cb({ok = true})
    if action == 'locations' then
        choosing = data.id
        revision = revision + 1
        removePreview()
        SendNUIMessage({type = 'close'})
        SetNuiFocus(false, false)
        local ok, opened = pcall(function() return spawn:OpenSelector(response.markers, config.brand) end)
        busy = false
        if not ok or not opened then restoreCharacters('map') end
    elseif response.deleted then
        skins[data.id] = nil
        revision = revision + 1
        removePreview()
        refresh()
    elseif response.created then
        finishLogin(response)
    end
end)

local function open(initialList)
    if active then return end
    active, busy = true, true
    DoScreenFadeOut(0)
    if not NetworkIsInTutorialSession() then NetworkStartSoloTutorialSession() end
    local untilTime = GetGameTimer() + 5000
    while not NetworkIsInTutorialSession() and GetGameTimer() < untilTime do Wait(50) end
    if pcall(lib.requestModel, male, config.modelTimeout) then
        SetPlayerModel(PlayerId(), male)
        SetModelAsNoLongerNeeded(male)
    end
    scene()
    ShutdownLoadingScreen()
    ShutdownLoadingScreenNui()
    SetNuiFocus(true, true)
    send({ type = 'loading' })
    DoScreenFadeIn(400)
    refresh(initialList)
end

RegisterNetEvent('qbx_core:client:playerLoggedOut', function()
    if GetInvokingResource() then return end
    open()
end)

CreateThread(function()
    exports.spawnmanager:setAutoSpawn(false)
    while not NetworkIsSessionStarted() do Wait(100) end
    Wait(250)
    if active or LocalPlayer.state.isLoggedIn then return end
    -- The client may still hold the last character's data after logout.
    local player = exports.qbx_core:GetPlayerData()
    local initialList
    if player and player.citizenid then
        initialList = request('list')
        if initialList.error == 'active' then return end
    end
    if not LocalPlayer.state.isLoggedIn then open(initialList) end
end)

AddEventHandler('onResourceStop', function(name)
    if name == 'akr_spawn' and choosing then restoreCharacters('dependency') end
    if name ~= GetCurrentResourceName() or not active then return end
    close()
    NetworkEndTutorialSession()
    DoScreenFadeIn(0)
end)
