local core = require('openmw.core')
local menu = require('openmw.menu')
local ui = require('openmw.ui')

local done = false

return {
    engineHandlers = {
        onFrame = function()
            if done then
                return
            end
            done = true
            print('CHECK: ui.setCursor with a magic effect record')
            local ok, result = pcall(ui.setCursor, core.magic.effects.records.fortifyhealth)
            print(string.format('OK: ui.setCursor with a magic effect record returned %s %s', ok, result))
            menu.quit()
        end,
    },
}
