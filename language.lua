-- Keep AKR independent from the language selected by QBox and ox_lib.
local function read(code)
    local raw = LoadResourceFile(GetCurrentResourceName(), 'locales/' .. code .. '.json')
    if not raw then return end
    local ok, data = pcall(json.decode, raw)
    if ok and type(data) == 'table' and type(data.ui) == 'table' then return data end
end

-- Only accept keys and value types defined in the English file.
local function overlay(base, translated)
    for key, value in pairs(base) do
        local replacement = translated[key]
        if type(value) == type(replacement) then
            if type(value) == 'table' then
                overlay(value, replacement)
            elseif replacement ~= '' then
                base[key] = replacement
            end
        end
    end
end

local language = assert(read('en'), 'Missing or invalid locales/en.json')
local code = GetConvar('akr_locale', 'en'):lower()
language.code = 'en'
if code ~= 'en' and code:match('^[a-z][a-z]$') then
    local translated = read(code)
    if translated then
        overlay(language, translated)
        language.code = code
    end
end

return language
