local core = require('openmw.core')
local menu = require('openmw.menu')

local secondsPerGame = 2

local step = 'start'
local since = 0

local function goTo(name)
    step = name
    since = core.getRealTime()
end

local function gameStarted()
    return menu.getState() == menu.STATE.Running and core.getRealTime() - since > secondsPerGame
end

return {
    engineHandlers = {
        onFrame = function()
            if step == 'start' then
                menu.newGame({ bypass = true })
                goTo('first game')
            elseif step == 'first game' and gameStarted() then
                print('CHECK: the player script registered a settings page in a coroutine, starting a new game')
                menu.newGame({ bypass = true })
                goTo('second game')
            elseif step == 'second game' and gameStarted() then
                print('CHECK: quitting, which releases the settings page')
                menu.quit()
                step = 'done'
            end
        end,
    },
}
