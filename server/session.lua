local pending = {}

-- QBox saves a new player immediately inside Login. During the apartment
-- selection it must keep PlayerData.position instead of saving the camera room.
local function release(src)
    local saved = pending[src]
    if not saved then return end
    pending[src] = nil
    local state = Player(src).state
    if state.inApartment == true then state:set('inApartment', saved.previous, false) end
end

local function login(src, id, payload, destination)
    local state = Player(src).state
    local session = {previous = state.inApartment, outside = destination and not destination.propertyId}
    pending[src] = session
    state:set('inApartment', true, false)
    local ok, result = pcall(function() return exports.qbx_core:Login(src, id, payload) end)
    -- Login can yield. A disconnect or unload may have invalidated this source.
    if pending[src] ~= session then return false end
    if not ok then
        release(src)
        error(result)
    end
    local player = result and exports.qbx_core:GetPlayer(src)
    local citizenId = player and player.PlayerData.citizenid
    if not citizenId or (id and citizenId ~= id) then
        release(src)
        return false
    end
    session.id = citizenId
    return citizenId
end

RegisterNetEvent('QBCore:Server:OnPlayerLoaded', function()
    local src = source
    local session = pending[src]
    if not session or not session.id then return end
    local player = exports.qbx_core:GetPlayer(src)
    if not player or player.PlayerData.citizenid ~= session.id then return end
    release(src)
    if session.outside and player.PlayerData.metadata.currentPropertyId then
        exports.qbx_core:SetMetadata(src, 'currentPropertyId', nil)
    end
end)
AddEventHandler('QBCore:Server:OnPlayerUnload', release)
AddEventHandler('playerDropped', function() pending[source] = nil end)
AddEventHandler('onResourceStop', function(name)
    if name ~= GetCurrentResourceName() then return end
    for src in pairs(pending) do release(src) end
end)

return login
