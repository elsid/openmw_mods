local input = require('openmw.input')
local nearby = require('openmw.nearby')
local self = require('openmw.self')
local util = require('openmw.util')

return {
    engineHandlers = {
        onKeyPress = function(e)
            if e.code == input.KEY.Z then
                nearby.castRay(self.position, self.position + util.vector3(10, 10, 10), {
                    ignore = nearby.actors,
                })
            end
        end
    },
}
