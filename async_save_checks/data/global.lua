-- Global script of the save checks: run_async_save_checks.py adds it to a copy of the test_lua_api suite.

local world = require('openmw.world')

return {
    eventHandlers = {
        saveCheckKillPlayer = function()
            world.players[1]:sendEvent('saveCheckKillPlayer')
        end,
    },
}
