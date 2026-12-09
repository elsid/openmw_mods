-- Global script of first_person_depth_clear_check: passes the steps to the player and pauses the world.

local world = require('openmw.world')

return {
    eventHandlers = {
        firstPersonDepthClearCheckReady = function()
            world.players[1]:sendEvent('firstPersonDepthClearCheckReady')
        end,
        firstPersonDepthClearCheckScreenshot = function()
            world.players[1]:sendEvent('firstPersonDepthClearCheckScreenshot')
        end,
        firstPersonDepthClearCheckPause = function()
            world.pause('firstPersonDepthClearCheck')
        end,
    },
}
