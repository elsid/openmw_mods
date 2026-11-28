local self = require('openmw.self')
local types = require("openmw.types")

return {
    engineHandlers = {
        onUpdate = function()
            for _ = 1, 10 do
                local _ = types.Actor.stats.dynamic.health(self).current
            end
        end
    }
}
