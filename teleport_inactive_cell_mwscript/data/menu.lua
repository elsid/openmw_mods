local menu = require('openmw.menu')
local storage = require('openmw.storage')

local started = false
local done = false

return {
    engineHandlers = {
        onFrame = function()
            if done then
                return
            elseif not started then
                if menu.getState() == menu.STATE.NoGame then
                    menu.newGame({ bypass = true })
                    started = true
                end
                return
            end
            local result = storage.globalSection('TeleportInactiveCellMwscript'):get('result')
            if result then
                print(result)
                menu.quit()
                done = true
            end
        end,
    },
}
