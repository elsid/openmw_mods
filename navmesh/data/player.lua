local core = require('openmw.core')
local nearby = require('openmw.nearby')
local self = require('openmw.self')
local testing = require('testing_util')

local RADIUS = 4096
local POINTS = 300
-- Frames to wait for the navmesh around the player to be generated.
local NAVMESH_FRAMES = 1000

local options = { includeFlags = nearby.NAVIGATOR_FLAGS.Walk }

local function waitForNavMeshPosition()
    for _ = 1, NAVMESH_FRAMES do
        local position = nearby.findNearestNavMeshPosition(self.position, options)
        if position ~= nil then
            return position
        end
        coroutine.yield()
    end
    return nil
end

-- One query per frame, each point marked with a pillow by the global script.
testing.registerLocalTest('random points around the player should be found on the navmesh every frame', function()
    local position = waitForNavMeshPosition()
    testing.expect(position ~= nil, 'no navmesh position near the player')
    local found = 0
    for _ = 1, POINTS do
        local point = nearby.findRandomPointAroundCircle(position, RADIUS, options)
        if point ~= nil then
            found = found + 1
            core.sendGlobalEvent('placePillow', point)
        end
        coroutine.yield()
    end
    testing.expectEqual(found, POINTS)
end)

return {
    engineHandlers = {
        onFrame = testing.updateLocal,
    },
    eventHandlers = testing.localEventHandlers,
}
