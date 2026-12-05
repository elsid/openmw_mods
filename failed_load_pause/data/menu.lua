local core = require('openmw.core')
local menu = require('openmw.menu')

local description = 'failed_load_pause'
local secondsToWait = 3
local step = 'start'
local startRealTime
local startSimulationTime

local function findSlot(dir)
    for slot, save in pairs(menu.getSaves(dir)) do
        if save.description == description then
            return slot
        end
    end
end

local function finish(message)
    print(message)
    menu.quit()
    step = 'done'
end

return {
    engineHandlers = {
        onFrame = function()
            local state = menu.getState()
            if step == 'start' then
                if state == menu.STATE.NoGame then
                    menu.newGame({ bypass = true })
                    step = 'first game'
                end
            elseif step == 'first game' then
                if state == menu.STATE.Running then
                    menu.saveGame(description)
                    local dir = menu.getCurrentSaveDir()
                    local slot = findSlot(dir)
                    menu.loadGame(dir, slot)
                    menu.deleteGame(dir, slot)
                    step = 'failed load'
                end
            elseif step == 'failed load' then
                if state == menu.STATE.NoGame then
                    menu.newGame({ bypass = true })
                    step = 'second game'
                end
            elseif step == 'second game' then
                if state == menu.STATE.Running then
                    startRealTime = core.getRealTime()
                    startSimulationTime = core.getSimulationTime()
                    step = 'measure'
                end
            elseif step == 'measure' then
                local realTime = core.getRealTime() - startRealTime
                if realTime >= secondsToWait then
                    local simulationTime = core.getSimulationTime() - startSimulationTime
                    if simulationTime > 0 then
                        finish(string.format(
                            'OK: the game started after a failed load runs: %.2f s of simulation time in %.2f s',
                            simulationTime, realTime))
                    else
                        finish(string.format(
                            'FAIL: the game started after a failed load is paused: no simulation time in %.2f s',
                            realTime))
                    end
                end
            end
        end,
    },
}
