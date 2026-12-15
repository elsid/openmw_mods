local menu = require('openmw.menu')

local expectedError = 'menu.saveGame can only be used in a running game'
local done = false

return {
    engineHandlers = {
        onFrame = function()
            if done then
                return
            end
            done = true
            local ok, err = pcall(menu.saveGame, 'save_without_game_crash')
            if ok then
                print('FAIL: menu.saveGame without a game did not fail')
            elseif err ~= expectedError then
                print(string.format('FAIL: menu.saveGame without a game failed with %q, expected %q', err,
                    expectedError))
            else
                print('OK: menu.saveGame without a game failed with the expected error')
            end
            menu.quit()
        end,
    },
}
