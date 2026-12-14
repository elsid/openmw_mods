local core = require('openmw.core')
local menu = require('openmw.menu')

local secondsBeforeSave = 3
local secondsAfterSave = 3

local step = 'start'
local since = 0

local function goTo(name)
    step = name
    since = core.getRealTime()
end

return {
    engineHandlers = {
        onFrame = function()
            local elapsed = core.getRealTime() - since
            if step == 'start' and menu.getState() == menu.STATE.NoGame then
                menu.newGame({ bypass = true })
                goTo('game')
            elseif step == 'game' and menu.getState() == menu.STATE.Running and elapsed > secondsBeforeSave then
                print('CHECK: saving the game')
                menu.saveGame('save_once')
                goTo('saved')
            elseif step == 'saved' and elapsed > secondsAfterSave then
                print('OK: saved the game once')
                menu.quit()
                goTo('done')
            end
        end,
    },
}
