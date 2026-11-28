local world = require('openmw.world')

local pillow = nil

local function onFindRandomPointAroundCircle(position)
    pillow = world.createObject('misc_uni_pillow_01', 1)
    pillow:teleport('', position)
end

return {
    eventHandlers = {
        findRandomPointAroundCircle = onFindRandomPointAroundCircle,
    },
}
