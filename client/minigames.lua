-- FILE: client/minigames.lua
-- Baasha Studio — baasha_events — the fishing timing minigame. The timing itself runs in Lua (so the
-- player never loses control of the game); the NUI only draws the bar.

Minigames = {
    active = false,
}

--- Start the fishing timing minigame. The player presses E to stop the bar.
---@return boolean started
function Minigames.Fishing()
    if Minigames.active then return false end
    if not Client.run then return false end

    local duration = tonumber((Config.Fishing or {}).minigameMs) or 2600
    Minigames.active = true
    Client.Send('minigame', {
        kind = 'fishing',
        duration = duration,
        perfect = (Config.Fishing or {}).perfectMs or 520,
        target = 0.82,
    })

    local startedAt = GetGameTimer()
    local pressed = false
    local quality = 0.0

    CreateThread(function()
        while Minigames.active do
            Wait(0)
            local elapsed = GetGameTimer() - startedAt
            local position = math.min(1.0, elapsed / duration)

            if IsControlJustPressed(0, 38) or IsDisabledControlJustPressed(0, 38) then
                pressed = true
                quality = 1.0 - math.min(1.0, math.abs(position - 0.82) / 0.32)
                Minigames.Finish(quality, position)
                return
            end

            if elapsed >= duration then
                Minigames.Finish(0.0, 1.0)
                return
            end
        end
    end)

    -- hard timeout, so a closed NUI can never lock the minigame
    SetTimeout(duration + 4000, function()
        if Minigames.active then
            Minigames.active = false
            Client.Send('minigameHide')
        end
    end)

    return true
end

--- End the minigame and send the cast.
---@param quality number 0..1
---@param position number 0..1
function Minigames.Finish(quality, position)
    if not Minigames.active then return end
    Minigames.active = false
    Client.Send('minigameHide')

    if quality >= 0.15 then
        Client.Notify(quality >= 0.9 and L('minigame.perfect') or L('minigame.good'),
            quality >= 0.9 and 'success' or 'info')
        Client.Action('cast', { quality = BE.Round(quality, 3), position = BE.Round(position, 3) })
    else
        Client.Notify(L('minigame.miss'), 'error')
    end
end

--- The NUI can also answer (a click on the bar): accept it.
---@param data table
function Minigames.OnResult(data)
    if not Minigames.active then return end
    local quality = tonumber(data.quality)
    if not quality then
        Minigames.active = false
        Client.Send('minigameHide')
        return
    end
    Minigames.Finish(BE.Clamp(quality, 0.0, 1.0), tonumber(data.position) or 1.0)
end
