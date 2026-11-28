local self = require('openmw.self')
local types = require('openmw.types')

return {
    engineHandlers = {
        onUpdate = function()
            local health = types.Actor.stats.dynamic.health(self)
            if health.current > 0 then
                health.current = 0
            end
        end,
    },
}
