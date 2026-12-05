local menu = require('openmw.menu')
local ui = require('openmw.ui')

local framesToWait = 10
local frame = 0

return {
    engineHandlers = {
        onFrame = function()
            frame = frame + 1
            if frame == 1 then
                ui._setUiModeStack({ 'Interface' })
            elseif frame == framesToWait then
                print(string.format('OK: the Interface UI mode without a game did not crash in %d frames', frame))
                menu.quit()
            end
        end,
    },
}
