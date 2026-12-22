-- FILE: server/teams.lua
-- Baasha Studio — baasha_events — team assignment and scoring, shared by every team mode.

Teams = {}

local KEYS = { 'a', 'b' }

--- The team of a player, or nil.
---@param run table
---@param src number
---@return string|nil
function Teams.Of(run, src)
    local p = Runs.Player(run, src)
    return p and p.team or nil
end

--- How many players are in a team.
---@param run table
---@param team string
---@return number
function Teams.Count(run, team)
    local total = 0
    for _, p in pairs(run.players) do
        if p.team == team then total = total + 1 end
    end
    return total
end

--- true when the type uses teams.
---@param run table
---@return boolean
function Teams.Enabled(run)
    return run.settings.teams == true
end

--- Pick the team of a joining player. The server decides; the preference is only a hint.
---@param run table
---@param src number
---@param pref string|nil
---@return string|nil
function Teams.Assign(run, src, pref)
    if not Teams.Enabled(run) then return nil end

    local size = tonumber(run.settings.teamSize) or 0
    local countA, countB = Teams.Count(run, 'a'), Teams.Count(run, 'b')

    if pref == 'a' or pref == 'b' then
        local wanted = pref == 'a' and countA or countB
        if size <= 0 or wanted < size then return pref end
    end

    -- keep the teams level, and never fill one team while the other is empty
    if countA == 0 and countB > 0 then return 'a' end
    if countB == 0 and countA > 0 then return 'b' end
    if size > 0 then
        if countA >= size and countB < size then return 'b' end
        if countB >= size and countA < size then return 'a' end
    end
    return countA <= countB and 'a' or 'b'
end

--- The two team keys, in order.
---@return table
function Teams.Keys()
    return KEYS
end

--- The display name of a team.
---@param team string|nil
---@return string
function Teams.Name(team)
    local index = team == 'b' and 2 or 1
    return (Config.Teams.names or { 'Team A', 'Team B' })[index] or 'Team'
end

--- The RGB colour of a team (blips and markers).
---@param team string|nil
---@return number, number, number
function Teams.Colour(team)
    local index = team == 'b' and 2 or 1
    local hex = (Config.Teams.colours or { '#3b82f6', '#ef4444' })[index]
    return BE.HexToRgb(hex, 59, 130, 246)
end

--- The spawn points of a team (spawn_a / start_a, then the plain start).
---@param run table
---@param team string|nil
---@return table
function Teams.Spawns(run, team)
    local wanted = team == 'b' and 'start_b' or 'start_a'
    local alt = team == 'b' and 'spawn_b' or 'spawn_a'
    local list = Runs.Points(run, wanted)
    if #list == 0 then list = Runs.Points(run, alt) end
    if #list == 0 then list = Runs.Points(run, 'start') end
    if #list == 0 then list = Runs.Points(run, 'grid') end
    return list
end

--- One spawn point for a team, offset by the number of teammates already spawned.
---@param run table
---@param team string|nil
---@param index number|nil
---@return table|nil
function Teams.Spawn(run, team, index)
    local spawns = Teams.Spawns(run, team)
    if #spawns == 0 then return nil end
    local point = spawns[1]
    local offset = ((tonumber(index) or 1) - 1) % 6
    if offset == 0 then return point end
    local radians = math.rad(tonumber(point.heading) or 0.0)
    local fx, fy = -math.sin(radians), math.cos(radians)
    local rx, ry = fy, -fx
    local column = math.ceil(offset / 2)
    local side = (offset % 2 == 1) and 1 or -1
    return {
        x = point.x + fx * (column * 4.0) + rx * (side * 2.0),
        y = point.y + fy * (column * 4.0) + ry * (side * 2.0),
        z = point.z,
        heading = point.heading,
        kind = point.kind,
    }
end

--- Add points to a team and refresh every HUD of the run.
---@param run table
---@param team string
---@param amount number
function Teams.AddScore(run, team, amount)
    if team ~= 'a' and team ~= 'b' then return end
    run.teamScores = run.teamScores or { a = 0, b = 0 }
    run.teamScores[team] = (tonumber(run.teamScores[team]) or 0) + (tonumber(amount) or 0)
    Runs.HudNow(run)
end

---@param run table
---@param team string
---@return number
function Teams.Score(run, team)
    run.teamScores = run.teamScores or { a = 0, b = 0 }
    return tonumber(run.teamScores[team]) or 0
end

--- The teams, best score first.
---@param run table
---@return table { { team, score, players }, ... }
function Teams.Standings(run)
    local rows = {}
    for index = 1, #KEYS do
        local team = KEYS[index]
        rows[#rows + 1] = {
            team = team,
            name = Teams.Name(team),
            score = Teams.Score(run, team),
            players = Teams.Count(run, team),
        }
    end
    table.sort(rows, function(a, b) return a.score > b.score end)
    return rows
end

--- Every player of a team.
---@param run table
---@param team string
---@return table
function Teams.Players(run, team)
    local out = {}
    for src, p in pairs(run.players) do
        if p.team == team then out[#out + 1] = src end
    end
    return out
end
