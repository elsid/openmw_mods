local core = require('openmw.core')
local menu = require('openmw.menu')

local secondsPerGame = 2

local step = 'start'
local since = 0
local record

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
                record = core.weather.records[1]
                print(string.format('CHECK: kept the weather record %s, starting another new game', tostring(record)))
                menu.newGame({ bypass = true })
                goTo('second game')
            elseif step == 'second game' and gameStarted() then
                local ok, result = pcall(function() return string.format('%s %s', tostring(record), record.name) end)
                print(string.format('OK: the kept weather record after a new game: %s %s', ok, result))
                menu.quit()
                step = 'done'
            end
        end,
    },
}
