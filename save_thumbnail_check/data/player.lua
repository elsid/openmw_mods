-- Player script of save_thumbnail_check: takes the screenshot.

local debug = require('openmw.debug')

return {
    eventHandlers = {
        -- Event handlers run while the world is paused
        saveThumbnailCheckScreenshot = function()
            debug.takeScreenshot()
        end,
    },
}
