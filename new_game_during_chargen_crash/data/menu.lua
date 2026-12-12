local core = require('openmw.core')
local menu = require('openmw.menu')
local ui = require('openmw.ui')

-- Until the name dialog opens.
local waitSeconds = 120
local surviveSeconds = 10

local step = 'start'
local since = 0

local function goTo(name)
    step = name
    since = core.getRealTime()
end

local function elapsed()
    return core.getRealTime() - since
end

return {
    engineHandlers = {
        onFrame = function()
            if step == 'start' then
                menu.newGame()
                goTo('chargen')
            elseif step == 'chargen' then
                -- The new game loads in its first frame: count from the next one.
                if menu.getState() == menu.STATE.Running then
                    goTo('running')
                end
            elseif step == 'running' then
                local modes = table.concat(ui._getUiModeStack(), ' ')
                if modes:find('ChargenName') or elapsed() > waitSeconds then
                    print(string.format('CHECK: second new game during character generation, UI modes: [%s]', modes))
                    menu.newGame()
                    goTo('second')
                end
            elseif step == 'second' then
                if menu.getState() == menu.STATE.Running and elapsed() > surviveSeconds then
                    print('OK: a new game during character generation did not crash')
                    menu.quit()
                    step = 'done'
                end
            end
        end,
    },
}
