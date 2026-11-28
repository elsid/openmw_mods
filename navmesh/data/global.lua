local testing = require('testing_util')
local world = require('openmw.world')

-- Marks a random point found by the player script, to see where the points land.
local function placePillow(position)
    world.createObject('misc_uni_pillow_01', 1):teleport(world.players[1].cell, position)
end

local eventHandlers = { placePillow = placePillow }
for name, handler in pairs(testing.globalEventHandlers) do
    eventHandlers[name] = handler
end

return {
    engineHandlers = {
        onUpdate = testing.updateGlobal,
    },
    eventHandlers = eventHandlers,
}
