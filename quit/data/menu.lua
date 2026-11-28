local menu = require('openmw.menu')

return {
    engineHandlers = {
        onFrame = function()
            menu.quit()
        end,
    },
}
