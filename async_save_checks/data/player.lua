-- Player script of the save checks: run_async_save_checks.py adds it to a copy of the test_lua_api suite.

local self = require('openmw.self')
local types = require('openmw.types')

return {
    eventHandlers = {
        saveCheckKillPlayer = function()
            types.Actor.stats.dynamic.health(self).current = 0
        end,
    },
}
