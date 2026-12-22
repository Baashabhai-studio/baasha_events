-- FILE: client/types/photo_hunt.lua
-- Baasha Studio — baasha_events — photo hunt: the camera check (raycast and 35 degrees) is done by
-- Client.Aimed in client/main.lua before the photo action is sent. The shutter is played here.

local T = {}

--- Play the camera shutter when a photo is taken (called after the server accepts it).
function T.shutter()
    PlaySoundFrontend(-1, 'Camera_Shutter', 'CAMERA_SOUNDS', true)
end

function T.start(data) end
function T.stop() end
function T.onUpdate(data) end

EventTypes.SetClientHandler('photo_hunt', T)
return T
