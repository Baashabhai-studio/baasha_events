-- FILE: shared/utils.lua
-- Baasha Studio — baasha_events — small helpers shared by the client and the server.

BE = {}

local function debugPrint(...)
    if not Config.Debug then return end
    local parts = {}
    for index = 1, select('#', ...) do
        parts[#parts + 1] = tostring(select(index, ...))
    end
    print(('^3[baasha_events]^7 %s'):format(table.concat(parts, ' ')))
end

BE.Debug = debugPrint

--- The text of a locale key, with {name} placeholders replaced.
---@param key string
---@param vars table|nil
---@return string
function BE.L(key, vars)
    if type(key) ~= 'string' then return '' end
    local pack = (type(Locales) == 'table' and type(Locales[Config.Locale or 'en']) == 'table')
        and Locales[Config.Locale or 'en'] or nil
    local fallback = (type(Locales) == 'table' and type(Locales.en) == 'table') and Locales.en or {}
    local text = (pack and pack[key]) or fallback[key] or key
    if type(vars) == 'table' then
        text = text:gsub('%%?{([%w_]+)}', function(name)   -- 2026-12-22: the locales write %{name}; eat the % too
            local value = vars[name]
            if value == nil then return '{' .. name .. '}' end
            return tostring(value)
        end)
    end
    return text
end

L = BE.L

--- Trim a string and drop control characters. Never returns nil.
---@param value any
---@param maxLength number|nil
---@return string
function BE.Trim(value, maxLength)
    if type(value) == 'number' then value = tostring(value) end
    if type(value) ~= 'string' then return '' end
    local text = value:gsub('%c', ''):gsub('^%s+', ''):gsub('%s+$', '')
    local limit = tonumber(maxLength) or 200
    if #text > limit then text = text:sub(1, limit) end
    return text
end

function BE.Clamp(value, low, high)
    value = tonumber(value) or 0
    if value < low then return low end
    if value > high then return high end
    return value
end

function BE.Round(value, decimals)
    local factor = 10 ^ (tonumber(decimals) or 0)
    value = tonumber(value) or 0
    return math.floor(value * factor + 0.5) / factor
end

--- 12345 -> '12,345'
---@param value number
---@return string
function BE.Comma(value)
    local number = math.floor(tonumber(value) or 0)
    local negative = number < 0
    local text = tostring(math.abs(number))
    local out = text:reverse():gsub('(%d%d%d)', '%1,'):reverse()
    out = out:gsub('^,', '')
    if negative then out = '-' .. out end
    return out
end

--- 95 -> '1:35', 3725 -> '1:02:05'
---@param seconds number
---@return string
function BE.FormatTime(seconds)
    local total = math.max(0, math.floor(tonumber(seconds) or 0))
    local hours = math.floor(total / 3600)
    local minutes = math.floor((total % 3600) / 60)
    local secs = total % 60
    if hours > 0 then
        return ('%d:%02d:%02d'):format(hours, minutes, secs)
    end
    return ('%d:%02d'):format(minutes, secs)
end

--- '03:30' -> 210 minutes, or nil.
---@param text string
---@return number|nil
function BE.ParseClock(text)
    if type(text) ~= 'string' then return nil end
    local hour, minute = text:match('^(%d%d?):(%d%d)$')
    if not hour then return nil end
    local h, m = tonumber(hour), tonumber(minute)
    if not h or not m or h > 23 or m > 59 then return nil end
    return h * 60 + m
end

--- Minutes since midnight of the server clock.
---@return number
function BE.ClockNow()
    local now = os.date('*t')
    return (tonumber(now.hour) or 0) * 60 + (tonumber(now.min) or 0)
end

function BE.Dist(a, b)
    if type(a) ~= 'table' or type(b) ~= 'table' then return 9999.0 end
    local dx = (tonumber(a.x) or 0) - (tonumber(b.x) or 0)
    local dy = (tonumber(a.y) or 0) - (tonumber(b.y) or 0)
    local dz = (tonumber(a.z) or 0) - (tonumber(b.z) or 0)
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end

function BE.Dist2D(a, b)
    if type(a) ~= 'table' or type(b) ~= 'table' then return 9999.0 end
    local dx = (tonumber(a.x) or 0) - (tonumber(b.x) or 0)
    local dy = (tonumber(a.y) or 0) - (tonumber(b.y) or 0)
    return math.sqrt(dx * dx + dy * dy)
end

--- True when a table holds three real, finite coordinates.
---@param point table|nil
---@return boolean
function BE.ValidCoords(point)
    if type(point) ~= 'table' then return false end
    local x, y, z = tonumber(point.x), tonumber(point.y), tonumber(point.z)
    if not x or not y or not z then return false end
    if x ~= x or y ~= y or z ~= z then return false end
    if math.abs(x) > 10000.0 or math.abs(y) > 10000.0 or math.abs(z) > 3000.0 then return false end
    return true
end

--- A point table -> vec3, or false when it is not a real coordinate.
---@param point table|nil
---@return vector3|false
function BE.Vec(point)
    if not BE.ValidCoords(point) then return false end
    return vec3(tonumber(point.x) + 0.0, tonumber(point.y) + 0.0, tonumber(point.z) + 0.0)
end

--- '#facc15' -> 250, 204, 21
---@param hex string|nil
---@param fallbackR number|nil
---@param fallbackG number|nil
---@param fallbackB number|nil
---@return number, number, number
function BE.HexToRgb(hex, fallbackR, fallbackG, fallbackB)
    local r, g, b = tonumber(fallbackR) or 255, tonumber(fallbackG) or 255, tonumber(fallbackB) or 255
    if type(hex) ~= 'string' then return r, g, b end
    local value = hex:gsub('^#', '')
    if #value ~= 6 then return r, g, b end
    local number = tonumber(value, 16)
    if not number then return r, g, b end
    return math.floor(number / 65536) % 256, math.floor(number / 256) % 256, number % 256
end

--- A deep copy of plain tables (no metatables, no userdata).
---@param value any
---@return any
function BE.Copy(value)
    if type(value) ~= 'table' then return value end
    local out = {}
    for key, entry in pairs(value) do
        out[key] = BE.Copy(entry)
    end
    return out
end

--- pcall that returns success, result.
---@param fn function
---@param ... any
---@return boolean, any
function BE.Safe(fn, ...)
    if type(fn) ~= 'function' then return false, 'not_a_function' end
    return pcall(fn, ...)
end

--- json.encode that never throws and never returns nil.
---@param value any
---@return string
function BE.Json(value)
    local ok, encoded = pcall(json.encode, value)
    if not ok or type(encoded) ~= 'string' then return 'null' end
    return encoded
end

--- json.decode that never throws.
---@param text any
---@param fallback any
---@return any
function BE.Decode(text, fallback)
    if type(text) == 'table' then return text end
    if type(text) ~= 'string' or text == '' then return fallback end
    local ok, decoded = pcall(json.decode, text)
    if not ok or type(decoded) ~= 'table' then return fallback end
    return decoded
end

--- 'YYYY-MM-DD' in server local time.
---@param offsetDays number|nil
---@return string
function BE.Day(offsetDays)
    local stamp = os.time() + (tonumber(offsetDays) or 0) * 86400
    return os.date('%Y-%m-%d', stamp)
end

--- Local midnight of today, as seconds.
---@return number
function BE.DayStart()
    local now = os.date('*t')
    return os.time({
        year = now.year, month = now.month, day = now.day,
        hour = 0, min = 0, sec = 0, isdst = now.isdst,
    })
end

--- A random element of an array, or nil when it is empty.
---@param list table
---@return any
function BE.RandomOf(list)
    if type(list) ~= 'table' or #list == 0 then return nil end
    return list[math.random(1, #list)]
end

--- Fisher-Yates, in place.
---@param list table
---@return table
function BE.Shuffle(list)
    for index = #list, 2, -1 do
        local other = math.random(1, index)
        list[index], list[other] = list[other], list[index]
    end
    return list
end

--- A weighted pick. entries = { { weight = n, ... }, ... }
---@param entries table
---@return table|nil
function BE.PickWeighted(entries)
    if type(entries) ~= 'table' or #entries == 0 then return nil end
    local total = 0
    for index = 1, #entries do
        total = total + (tonumber(entries[index].chance or entries[index].weight) or 0)
    end
    if total <= 0 then return nil end
    local roll = math.random() * total
    local running = 0
    for index = 1, #entries do
        running = running + (tonumber(entries[index].chance or entries[index].weight) or 0)
        if roll <= running then return entries[index] end
    end
    return entries[#entries]
end

--- The number of entries of a table (array or map).
---@param list table|nil
---@return number
function BE.Count(list)
    if type(list) ~= 'table' then return 0 end
    local total = 0
    for _ in pairs(list) do total = total + 1 end
    return total
end

--- '1st', '2nd', '3rd', '4th'
---@param place number
---@return string
function BE.Ordinal(place)
    local number = math.floor(tonumber(place) or 0)
    local suffix = 'th'
    if number % 100 < 11 or number % 100 > 13 then
        local last = number % 10
        if last == 1 then suffix = 'st'
        elseif last == 2 then suffix = 'nd'
        elseif last == 3 then suffix = 'rd' end
    end
    return tostring(number) .. suffix
end

--- A safe identifier for logs and run ids.
---@return string
function BE.Uid()
    return ('%s-%d-%04d'):format(os.date('%H%M%S'), math.random(1000, 9999), math.random(0, 9999))
end

--- Clone a definition point list (so a run never edits the saved definition).
---@param points table
---@return table
function BE.CopyPoints(points)
    local out = {}
    if type(points) ~= 'table' then return out end
    for index = 1, #points do
        local point = points[index]
        if type(point) == 'table' and BE.ValidCoords(point) then
            out[#out + 1] = {
                kind = tostring(point.kind or ''),
                x = tonumber(point.x) + 0.0,
                y = tonumber(point.y) + 0.0,
                z = tonumber(point.z) + 0.0,
                heading = tonumber(point.heading) or 0.0,
                radius = tonumber(point.radius) or 0.0,
                height = tonumber(point.height) or 0.0,
                mode = type(point.mode) == 'string' and point.mode or nil,
                team = type(point.team) == 'string' and point.team or nil,
                label = type(point.label) == 'string' and point.label or nil,
            }
        end
    end
    return out
end

--- A random point in a circle, projected on the ground.
---@param centre table
---@param radius number
---@return table
function BE.RandomInCircle(centre, radius)
    local angle = math.random() * math.pi * 2
    local distance = math.sqrt(math.random()) * (tonumber(radius) or 0)
    return {
        x = (tonumber(centre.x) or 0) + math.cos(angle) * distance,
        y = (tonumber(centre.y) or 0) + math.sin(angle) * distance,
        z = tonumber(centre.z) or 0,
    }
end
