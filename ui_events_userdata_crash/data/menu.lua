local core = require('openmw.core')
local menu = require('openmw.menu')
local ui = require('openmw.ui')
local util = require('openmw.util')

local secondsToWait = 2

local step = 'start'
local since = 0

return {
    engineHandlers = {
        onFrame = function()
            if step == 'start' then
                print('CHECK: ui.create with a vector as events')
                local ok, result = pcall(ui.create, { layer = 'Windows', events = util.vector3(1, 2, 3) })
                print(string.format('CHECK: ui.create returned %s %s', ok, result))
                step = 'created'
                since = core.getRealTime()
            elseif step == 'created' and core.getRealTime() - since > secondsToWait then
                print('OK: the element with a vector as events did not crash')
                menu.quit()
                step = 'done'
            end
        end,
    },
}
