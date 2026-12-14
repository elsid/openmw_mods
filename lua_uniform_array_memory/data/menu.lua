local core = require('openmw.core')
local menu = require('openmw.menu')

local secondsToRun = 35

local started

return {
    engineHandlers = {
        onFrame = function()
            if started == nil then
                if menu.getState() == menu.STATE.NoGame then
                    menu.newGame({ bypass = true })
                    started = core.getRealTime()
                end
            elseif started ~= false and core.getRealTime() - started > secondsToRun then
                print('OK: ran for the whole time')
                menu.quit()
                started = false
            end
        end,
    },
}
