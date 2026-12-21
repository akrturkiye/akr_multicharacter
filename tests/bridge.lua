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
