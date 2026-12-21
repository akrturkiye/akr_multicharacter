local settings = require '@qbx_core.config.client'.characters
local countries = require '@qbx_core.data.nationalities'
local allowed = {}
for i = 1, #countries do allowed[countries[i]] = true end

local function maxBirthdate(today)
    today = today or os.date('*t')
    local y, m, d = today.year - 18, today.month, today.day
    if m == 2 and d == 29 then d = 28 end
    return ('%04d-%02d-%02d'):format(y, m, d)
end

local function validDate(value)
    if type(value) ~= 'string' or #value ~= 10 then return false end
    local y, m, d = value:match('^(%d%d%d%d)%-(%d%d)%-(%d%d)$')
    if not y or value < settings.dateMin or value > maxBirthdate() then return false end
    y, m, d = tonumber(y), tonumber(m), tonumber(d)
    local leap = y % 4 == 0 and (y % 100 ~= 0 or y % 400 == 0)
    local days = { 31, leap and 29 or 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 }
    return days[m] and d >= 1 and d <= days[m]
end

local function letter(c)
    return c >= 65 and c <= 90 or c >= 97 and c <= 122
        or c >= 192 and c <= 687 and c ~= 215 and c ~= 247
end

local function cleanName(value)
    if type(value) ~= 'string' or #value > 50 or not utf8.len(value) then return end
    value = value:gsub('^ +', ''):gsub(' +$', ''):gsub(' +', ' ')
    local separator, words, letters = true, 1, 0
    for _, c in utf8.codes(value) do
        if letter(c) then
            separator, letters = false, letters + 1
        elseif not separator and (c == 32 or c == 39 or c == 45 or c == 8217) then
            separator = true
            if c == 32 then words = words + 1 end
        else
            return
        end
    end
    if separator or letters < 2 or words > 5 then return end
    local lower = value:lower()
    if settings.profanityWords[lower] then return end
    for word in lower:gmatch('%S+') do
        if settings.profanityWords[word] then return end
    end
    return value
end

local function validate(data)
    if type(data) ~= 'table' then return nil, 'invalid' end
    local firstname, lastname = cleanName(data.firstname), cleanName(data.lastname)
    if not firstname or not lastname then return nil, 'name' end
    if not validDate(data.birthdate) then return nil, 'date' end
    if data.gender ~= 0 and data.gender ~= 1 then return nil, 'gender' end
    local nationality = data.nationality
    if settings.limitNationalities then
        if not allowed[nationality] then return nil, 'nationality' end
    else
        nationality = cleanName(nationality)
        if not nationality then return nil, 'nationality' end
    end

    return {
        firstname = firstname, lastname = lastname, birthdate = data.birthdate,
        nationality = nationality, gender = data.gender,
    }
end

return { validate = validate, maxBirthdate = maxBirthdate }
