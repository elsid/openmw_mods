-- Player script of first_person_depth_clear_check: readies the fists in first person and takes the screenshot.

local camera = require('openmw.camera')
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
        firstPersonDepthClearCheckReady = function()
            camera.setMode(camera.MODE.FirstPerson)
            types.Actor.setStance(self, types.Actor.STANCE.Weapon)
        end,
        -- Event handlers run while the world is paused
        firstPersonDepthClearCheckScreenshot = function()
            print(string.format('CHECK stance=%s camera=%s', types.Actor.getStance(self), camera.getMode()))
            debug.takeScreenshot()
        end,
    },
}
