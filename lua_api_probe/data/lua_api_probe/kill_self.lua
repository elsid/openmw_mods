-- Kills the actor it is added to: only a local script can set its own actor's health.
local self = require('openmw.self')
local types = require('openmw.types')

return {
    engineHandlers = {
        onInit = function()
            types.Actor.stats.dynamic.health(self).current = 0
        end,
    },
}
