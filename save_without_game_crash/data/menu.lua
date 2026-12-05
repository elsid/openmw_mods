local menu = require('openmw.menu')

return {
    engineHandlers = {
        onFrame = function()
            menu.saveGame('save_without_game_crash')
        end,
    },
}
