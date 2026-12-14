local core = require('openmw.core')
local menu = require('openmw.menu')
local ui = require('openmw.ui')

local description = 'death_question_flag'
local secondsPerGame = 2
-- Until the death animation ends.
local deathSeconds = 30
local secondsToWatch = 3

local step = 'start'
local since = 0
local saveDir
local simulationTime

local function goTo(name)
    step = name
    since = core.getRealTime()
end

local function elapsed()
    return core.getRealTime() - since
end

local function gameStarted()
    return menu.getState() == menu.STATE.Running and elapsed() > secondsPerGame
end

local function modes()
    return table.concat(ui._getUiModeStack(), ' ')
end

local function deleteSave()
    for slot, save in pairs(menu.getSaves(saveDir)) do
        if save.description == description then
            menu.deleteGame(saveDir, slot)
        end
    end
end

return {
    engineHandlers = {
        onFrame = function()
            if step == 'start' then
                menu.newGame({ bypass = true })
                goTo('first game')
            elseif step == 'first game' and gameStarted() then
                menu.saveGame(description)
                saveDir = menu.getCurrentSaveDir()
                core.sendGlobalEvent('DeathQuestionFlagKillPlayer')
                goTo('first death')
            elseif step == 'first death' and (menu.getState() == menu.STATE.Ended or elapsed() > deathSeconds) then
                goTo('question')
            elseif step == 'question' and elapsed() > secondsToWatch then
                print(string.format('CHECK: first death with a save, UI modes: [%s], starting a new game', modes()))
                menu.newGame({ bypass = true })
                goTo('second game')
            elseif step == 'second game' and gameStarted() then
                core.sendGlobalEvent('DeathQuestionFlagKillPlayer')
                goTo('second death')
            elseif step == 'second death' and (menu.getState() == menu.STATE.Ended or elapsed() > deathSeconds) then
                goTo('settle')
            elseif step == 'settle' and elapsed() > secondsToWatch then
                simulationTime = core.getSimulationTime()
                goTo('watch')
            elseif step == 'watch' and elapsed() > secondsToWatch then
                local advanced = core.getSimulationTime() - simulationTime
                local message = string.format(
                    'second death without a save, UI modes: [%s], simulation time %.2f s in %.2f s',
                    modes(), advanced, elapsed())
                if modes():find('MainMenu') and advanced == 0 then
                    print('OK: ' .. message)
                else
                    print('FAIL: ' .. message)
                end
                deleteSave()
                menu.quit()
                step = 'done'
            end
        end,
    },
}
