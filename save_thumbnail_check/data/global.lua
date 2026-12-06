-- Global script of save_thumbnail_check: moves the player to the view and pauses the world.

local util = require('openmw.util')
local world = require('openmw.world')

return {
    eventHandlers = {
        saveThumbnailCheckTeleport = function()
            world.players[1]:teleport('Museum of Wonders', util.vector3(0, -1500, 111), util.transform.identity)
        end,
        saveThumbnailCheckScreenshot = function()
            world.players[1]:sendEvent('saveThumbnailCheckScreenshot')
        end,
        saveThumbnailCheckPause = function()
            world.pause('saveThumbnailCheck')
        end,
    },
}
