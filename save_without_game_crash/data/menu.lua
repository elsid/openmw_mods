local menu = require('openmw.menu')

local done = false

return {
    engineHandlers = {
        onFrame = function()
            if done then
                return
            end
            done = true
            print('state: ' .. menu.getState())
            print('saveGame without a game:', pcall(menu.saveGame, 'save_without_game_crash'))
            menu.quit()
        end,
    },
}
