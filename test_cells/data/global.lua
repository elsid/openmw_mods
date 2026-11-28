local testing = require('testing_util')
local types = require('openmw.types')
local world = require('openmw.world')

-- Frames to wait for the player to arrive after a teleport.
local ARRIVAL_FRAMES = 10
-- Cells listed in a failure message.
local LISTED_CELLS = 20

local function isNan(value)
    return value ~= value
end

-- Position and rotation to teleport the player to: the destination of the first door of the cell, of an ESM4 door,
-- or the first object; nil for an empty cell.
local function getTeleportTarget(cell)
    for _, door in ipairs(cell:getAll(types.Door)) do -- luacheck: ignore 512 (first object only)
        return types.Door.destPosition(door), types.Door.destRotation(door)
    end
    for _, door in ipairs(cell:getAll(types.ESM4Door)) do -- luacheck: ignore 512 (first object only)
        local rotation = types.ESM4Door.destRotation(door)
        local z, y, x = rotation:getAnglesZYX()
        if isNan(x) or isNan(y) or isNan(z) then
            error(string.format('ESM4 door %s of cell %s has a NaN destination rotation', door, cell.id))
        end
        return types.ESM4Door.destPosition(door), rotation
    end
    for _, object in ipairs(cell:getAll()) do -- luacheck: ignore 512 (first object only)
        return object.position, object.rotation
    end
    return nil, nil
end

local function waitForArrival(player, cell)
    for _ = 1, ARRIVAL_FRAMES do
        coroutine.yield()
        if player.cell.id == cell.id then
            return true
        end
    end
    return false
end

testing.registerGlobalTest('player should arrive in every interior cell teleported to', function()
    local player = world.players[1]
    local missed = {}
    local visited = 0
    for _, cell in ipairs(world.cells) do
        if not cell.isExterior then
            local position, rotation = getTeleportTarget(cell)
            if position == nil then
                position = player.position
            end
            player:teleport(cell, position, rotation)
            if waitForArrival(player, cell) then
                visited = visited + 1
            else
                table.insert(missed, cell.id)
            end
        end
    end
    print(string.format('Visited %d interior cells, missed %d', visited, #missed))
    local listed = {}
    for i = 1, math.min(#missed, LISTED_CELLS) do
        listed[i] = missed[i]
    end
    testing.expectEqual(#missed, 0, 'missed cells: ' .. table.concat(listed, ', '))
end)

return {
    engineHandlers = {
        onUpdate = testing.updateGlobal,
    },
    eventHandlers = testing.globalEventHandlers,
}
