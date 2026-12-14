local menu = require('openmw.menu')

local started = false

return {
    engineHandlers = {
        onFrame = function()
            if not started then
                menu.newGame({ bypass = true })
                started = true
            end
        end,
    },
    eventHandlers = {
        SpellRemoveSelectedDone = function()
            menu.quit()
        end,
    },
}
