local menu = require('openmw.menu')

local state = 'init'

return {
    engineHandlers = {
        onFrame = function()
            if state == 'init' then
                menu.newGame()
                state = 'saveGame'
                return
            end
            if state == 'saveGame' then
                state = 'done'
                menu.saveGame('delete_game')
                menu.deleteGame(' - 1', 'delete_game.omwsave')
                menu.quit()
                return
            end
        end,
    },
}
