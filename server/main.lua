local core = exports.qbx_core
local settings = require '@qbx_core.config.client'.characters
local limits = require '@qbx_core.config.server'.characters
local starterItems = require '@qbx_core.config.shared'.starterItems
if not settings.useExternalCharacters then return end
local identity = require 'server.identity'
local log = require 'language'.log
local login = require 'server.session'
local spawn = exports.akr_spawn

local requests, locks = {}, {}
local function failure(reason)
    return { ok = false, error = reason }
end

local function decode(value)
    if type(value) == 'table' then return value end
    if type(value) ~= 'string' then return {} end
    local ok, result = pcall(json.decode, value)
    if ok and type(result) == 'table' then return result end
    return {}
end

local function account(src)
    local primary = GetPlayerIdentifierByType(src, 'license2')
    local secondary = GetPlayerIdentifierByType(src, 'license')
    if not primary and not secondary then return end
    local overrides = limits.playersNumberOfCharacters
    return {
        src = src, a = primary or secondary, b = secondary or primary,
        limit = overrides[primary] or overrides[secondary] or limits.defaultNumberOfCharacters,
    }
end

local function connected(ctx)
    return requests[ctx.src] == ctx.session and GetPlayerName(ctx.src) ~= nil
end

local function list(ctx)
    local rows = MySQL.query.await([[
        SELECT citizenid, charinfo, money, job FROM players
        WHERE license IN (?, ?) ORDER BY cid, id
    ]], {ctx.a, ctx.b})
    local characters = {}
    for i = 1, #rows do
        local row = rows[i]
        local info, money, job = decode(row.charinfo), decode(row.money), decode(row.job)
        characters[i] = {
            id = row.citizenid, firstname = info.firstname, lastname = info.lastname,
            birthdate = info.birthdate, nationality = info.nationality, gender = info.gender,
            job = job.label, grade = type(job.grade) == 'table' and job.grade.name or nil,
            cash = tonumber(money.cash) or 0, bank = tonumber(money.bank) or 0,
        }
    end
    return {
        ok = true, characters = characters, limit = ctx.limit, canDelete = settings.enableDeleteButton,
        min = settings.dateMin, max = identity.maxBirthdate(),
    }
end

local function preview(ctx, id)
    local row = MySQL.single.await([[
        SELECT s.skin FROM players p JOIN playerskins s ON s.citizenid = p.citizenid
        WHERE p.citizenid = ? AND p.license IN (?, ?) AND s.active = 1
        ORDER BY s.id DESC LIMIT 1
    ]], {id, ctx.a, ctx.b})
    return { ok = true, skin = row and row.skin }
end

local function currentCharacter(ctx, id)
    if not connected(ctx) then return false end
    local player = core:GetPlayer(ctx.src)
    return player and player.PlayerData.citizenid == id
end

local function giveItems(ctx, id)
    local inventory = exports.ox_inventory
    local deadline = GetGameTimer() + 15000
    while currentCharacter(ctx, id) do
        local inv = inventory:GetInventory(ctx.src)
        if inv and inv.owner == id then
            for i = 1, #starterItems do
                local item = starterItems[i]
                local metadata = item.metadata
                if type(metadata) == 'function' then metadata = metadata(ctx.src) end
                if not currentCharacter(ctx, id) then return end
                local success, reason = inventory:AddItem(ctx.src, item.name, item.amount, metadata)
                if not success then
                    print(('[akr_multicharacter] %s / %s / %s (%s)'):format(id, log.giveItem, item.name, reason))
                end
            end
            return
        end
        if GetGameTimer() >= deadline then
            print(('[akr_multicharacter] %s / %s'):format(id, log.inventoryTimeout))
            return
        end
        Wait(100)
    end
end

local function create(ctx, data)
    local info, reason = identity.validate(data)
    if not info then return failure(reason) end
    if GetResourceState('ox_inventory') ~= 'started' or GetResourceState('qbx_idcard') ~= 'started'
        or GetResourceState('qbx_properties') ~= 'started' or GetResourceState('illenium-appearance') ~= 'started' then
        return failure('dependency')
    end
    local rows = MySQL.query.await('SELECT cid FROM players WHERE license IN (?, ?)', {ctx.a, ctx.b})
    if #rows >= ctx.limit then return failure('full') end
    local occupied = {}
    for i = 1, #rows do occupied[tonumber(rows[i].cid) or 0] = true end
    local cid = 1
    while occupied[cid] do cid = cid + 1 end
    info.cid = cid
    if not connected(ctx) or core:GetPlayer(ctx.src) then return failure('active') end
    local id = login(ctx.src, nil, {charinfo = info})
    if not id then return failure('login') end
    local ok, err = pcall(giveItems, ctx, id)
    if not ok then print(('[akr_multicharacter] %s / %s / %s'):format(id, log.starterItems, err)) end
    if not currentCharacter(ctx, id) then return failure('login') end
    return { ok = true, created = true }
end

-- The stock QBox export starts an asynchronous transaction. Its return value
-- is not a success flag. The server-only event is emitted after the commit.
local deletions = {}
AddEventHandler('qbx_core:server:characterDeleted', function(id)
    local pending = deletions[id]
    if pending then
        deletions[id] = nil
        pending:resolve(true)
    end
end)

local function deleteCharacter(ctx, id, confirmation)
    if not settings.enableDeleteButton then return failure('disabled') end
    -- Match the form limit even for existing names containing multibyte characters.
    if type(confirmation) ~= 'string' or #confirmation == 0 or #confirmation > 101 * 4
        or (utf8.len(confirmation) or math.huge) > 101 then
        return failure('confirm')
    end
    local row = MySQL.single.await([[
        SELECT citizenid, charinfo FROM players WHERE citizenid = ? AND license IN (?, ?)
    ]], {id, ctx.a, ctx.b})
    if not row or row.citizenid ~= id then return failure('missing') end
    local info = decode(row.charinfo)
    if type(info.firstname) ~= 'string' or type(info.lastname) ~= 'string'
        or confirmation ~= info.firstname .. ' ' .. info.lastname then
        return failure('confirm')
    end
    if not connected(ctx) or core:GetPlayer(ctx.src) or core:GetPlayerByCitizenId(id) or deletions[id] then
        return failure('active')
    end
    local pending = promise.new()
    deletions[id] = pending
    SetTimeout(15000, function()
        if deletions[id] == pending then
            deletions[id] = nil
            pending:resolve(false)
        end
    end)
    local ok, err = pcall(function() core:DeleteCharacter(id) end)
    if not ok then
        deletions[id] = nil
        error(err)
    end
    if not Citizen.Await(pending) then return failure('delete') end
    return { ok = true, deleted = true }
end

local function handle(ctx, action, data)
    if core:GetPlayer(ctx.src) then return failure('active') end
    if action == 'list' then return list(ctx) end
    if (action == 'create' or action == 'locations' or action == 'play') and GetResourceState('akr_spawn') ~= 'started' then
        return failure('dependency')
    end
    if action == 'create' then return create(ctx, data) end
    local id = type(data) == 'table' and data.id
    if type(id) ~= 'string' or #id < 1 or #id > 50 or not utf8.len(id) then return failure('invalid') end
    if action == 'preview' then return preview(ctx, id) end
    if action == 'delete' then return deleteCharacter(ctx, id, data.confirmation) end
    if action == 'locations' then return spawn:GetLocations(ctx.src, id) end
    if type(data.key) ~= 'string' or #data.key > 40 then return failure('destination') end
    local result = spawn:ResolveDestination(ctx.src, id, data.key)
    if not result.ok then return result end
    if not connected(ctx) or core:GetPlayer(ctx.src) or core:GetPlayerByCitizenId(id) or deletions[id] then
        return failure('active')
    end
    if not login(ctx.src, id, nil, result.destination) then return failure('login') end
    return result
end

local cooldown = { list = 800, preview = 160, locations = 500, play = 1000, create = 2000, delete = 2000 }
lib.callback.register('akr_multicharacter:request', function(src, action, data)
    if type(action) ~= 'string' or not cooldown[action] then return failure('invalid') end
    local now = GetGameTimer()
    local session = requests[src] or {}
    requests[src] = session
    if session[action] and now >= session[action] and now - session[action] < cooldown[action] then return failure('slow') end
    session[action] = now
    local ctx = account(src)
    if not ctx then return failure('license') end
    ctx.session = session

    -- Serialize mutations across both license aliases, including database yields.
    local writing = action == 'play' or action == 'create' or action == 'delete'
    local busyKey = action .. 'Busy'
    if locks[ctx.a] or locks[ctx.b] or session[busyKey] then return failure('busy') end
    if writing then locks[ctx.a], locks[ctx.b] = true, true end
    session[busyKey] = true
    local ok, result = pcall(handle, ctx, action, data)
    session[busyKey] = nil
    if writing then locks[ctx.a], locks[ctx.b] = nil, nil end
    if not ok then
        print(('[akr_multicharacter] %s / %s / %s'):format(src, action, result))
        return failure('server')
    end
    if not connected(ctx) then return failure('license') end
    return result
end)

AddEventHandler('playerDropped', function()
    requests[source] = nil
end)
