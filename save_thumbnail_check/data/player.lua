-- Player script of save_thumbnail_check: takes the screenshot.

local debug = require('openmw.debug')
local self = require('openmw.self')
local types = require('openmw.types')

-- Input reaching the window must not move the player or the camera, and neither may vanity mode.
local function disableControls()
    for _, key in ipairs({ 'Controls', 'Fighting', 'Jumping', 'Looking', 'Magic', 'ViewMode', 'VanityMode' }) do
        types.Player.setControlSwitch(self, types.Player.CONTROL_SWITCH[key], false)
    end
end

return {
    engineHandlers = {
        onInit = disableControls,
        onLoad = disableControls,
    },
    eventHandlers = {
        -- Event handlers run while the world is paused
        saveThumbnailCheckScreenshot = function()
            debug.takeScreenshot()
        end,
    },
}
