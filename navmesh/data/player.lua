local core = require('openmw.core')
local nearby = require('openmw.nearby')
local self = require('openmw.self')

local function onUpdate()
    local radius = 4096
    local options = {includeFlags = nearby.NAVIGATOR_FLAGS.Walk}
    local position = nearby.findNearestNavMeshPosition(self.position, options)
    local result = nearby.findRandomPointAroundCircle(position, radius, options)
    core.sendGlobalEvent('findRandomPointAroundCircle', result)
end

return {
    engineHandlers = {
        onUpdate = onUpdate,
    },
}
