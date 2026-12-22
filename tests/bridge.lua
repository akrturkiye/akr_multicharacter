-- Standalone Lua has no FiveM filesystem or JSON decoder. Use small locale
-- fixtures unless the test runner provides the real files and decoder.
function GetCurrentResourceName() return 'akr_multicharacter' end
if not LoadResourceFile then
    function LoadResourceFile(resource, path)
        if path ~= 'locales/en.json' and path ~= 'locales/tr.json' then return nil end
        local tr = path == 'locales/tr.json'
        if resource == 'akr_spawn' then
            return {ui = {title = tr and 'Doğma yeri' or 'Spawn location'},
                destinations = {last = tr and 'Son konum' or 'Last location', start = 'Starting point'}}
        end
        return {ui = {create = tr and 'Yeni karakter' or 'New character'}, log = {createPreview = 'Preview'}}
    end
    json = {decode = function(value)
        if value == 'saved' then return {model = 'mp_f_freemode_01'} end
        return value
    end}
end

-- Load akr_spawn with a separate module cache, exports and NUI handlers.
return function(script, overrides)
    local root = 'resources/[AKR]/akr_spawn/'
    local env = setmetatable(overrides or {}, {__index = _G})
    local api, modules = {}, {}
    exports.akr_spawn = api
    env.GetCurrentResourceName = function() return 'akr_spawn' end
    env.GetInvokingResource = function() return 'akr_multicharacter' end
    env.exports = setmetatable({}, {
        __index = exports,
        __call = function(_, name, fn)
            api[name] = function(_, ...) return fn(...) end
        end
    })
    env.require = function(name)
        if name:sub(1,1) == '@' then return require(name) end
        if not modules[name] then
            modules[name] = assert(loadfile(root .. name:gsub('%.','/') .. '.lua','t',env))()
        end
        return modules[name]
    end
    assert(loadfile(root .. script .. '/main.lua','t',env))()
    return env
end
