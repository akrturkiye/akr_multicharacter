-- Offline text check for the qbx_core 1.24.1 layout documented in README.md.
-- The files are never executed. A different implementation needs manual review.
local root = arg[1] or 'resources/[qbx]/qbx_core'
local failures = 0

local function check(ok, path, expectation)
    if not ok then failures = failures + 1 end
    print(('[%s] %s | %s'):format(ok and 'OK' or 'REVIEW', path, expectation))
end

local function read(path)
    local file = assert(io.open(root .. '/' .. path, 'rb'))
    local text = assert(file:read('a'))
    file:close()
    -- Ignore a UTF-8 BOM, Lua comments and formatting in the documented snippets.
    return text:gsub('^\239\187\191', ''):gsub('%-%-%[(=*)%[.-%]%1%]', '')
        :gsub('%-%-[^\r\n]*', ''):gsub('"', "'"):gsub('%s+', '')
end

local settings = read('config/client.lua')
local characters = read('server/character.lua')
local player = read('server/player.lua')

for _, key in ipairs({'useExternalCharacters', 'startingApartment'}) do
    check(settings:find(key .. '=true[,}]'), 'config/client.lua', key .. ' = true')
end

local flag = "require'config.client'.characters.useExternalCharacters"
local guard = 'if' .. flag .. 'thenreturnend'
check(characters:sub(1, #guard) == guard, 'server/character.lua', 'early return before registrations')

local event = 'qbx_core:server:deleteCharacter'
local registration = "lib.callback.register('" .. event .. "',DeleteCharacter)"
local block = 'ifnot' .. flag .. 'then' .. registration .. 'end'
local _, count = player:gsub(event, '')
check(count == 1 and player:find(block, 1, true), 'server/player.lua', 'one guarded delete callback')
check(player:find("exports('DeleteCharacter',ForceDeleteCharacter)", 1, true),
    'server/player.lua', 'DeleteCharacter export preserved')

if failures > 0 then error('Review qbx_core against the installation guide', 0) end
