local menu = require('openmw.menu')
local core = require('openmw.core')

local state = 'init'

return {
    engineHandlers = {
        onFrame = function()
            if state == 'init' then
                menu.newGame()
                state = 'vfs'
                return
            end
            if state == 'vfs' then
                core.sendGlobalEvent('run')
                state = 'wait'
                return
            end
            if state == 'wait' then
                return
            end
            if state == 'newGame' then
                menu.newGame()
                state = 'done'
                return
            end
            if state == 'done' then
                menu.quit()
                return
            end
        end,
    },
    eventHandlers = {
        finished = function()
            state = 'newGame'
        end
    }
}
