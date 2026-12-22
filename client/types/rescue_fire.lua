-- FILE: client/types/rescue_fire.lua
-- Baasha Studio — baasha_events — rescue: NPC kills are reported by gameEventTriggered in
-- client/main.lua, freeing the hostage and the extraction use the generic [E] interaction.

local T = {}

function T.start(data) end
function T.stop() end
function T.onUpdate(data) end

EventTypes.SetClientHandler('rescue_fire', T)
return T
