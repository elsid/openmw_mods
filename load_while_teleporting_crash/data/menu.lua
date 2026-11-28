local core = require('openmw.core')
local menu = require('openmw.menu')
local common = require('common')

local teleported = false

return {
    engineHandlers = {
        onFrame = common.makeCoroutineWithErrorReporting(function()
            print(string.format('[%s] starting a new game', core.getSimulationTime()))
            menu.newGame()
            coroutine.yield()

            print(string.format('[%s] initializing player', core.getSimulationTime()))
            core.sendGlobalEvent('initPlayer')
            coroutine.yield()

            print(string.format('[%s] saving game', core.getSimulationTime()))
            menu.saveGame('load_while_teleporting_crash')
            coroutine.yield()

            print(string.format('[%s] teleporting', core.getSimulationTime()))
            core.sendGlobalEvent('teleport')

            while not teleported do
                coroutine.yield()
            end

            print(string.format('[%s] loading game', core.getSimulationTime()))
            menu.loadGame(' - 1', 'load_while_teleporting_crash.omwsave')
            coroutine.yield()

            print(string.format('[%s] quitting', core.getSimulationTime()))
            menu.quit()
        end),
    },
    eventHandlers = {
        teleported = function()
            print(string.format('[%s] teleported', core.getSimulationTime()))
            teleported = true
        end,
    }
}
