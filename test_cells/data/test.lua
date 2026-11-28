local testing = require('testing_util')
local util = require('openmw.util')
local world = require('openmw.world')
local types = require('openmw.types')

local player = nil

local function getExteriorCellSize(cell)
    if cell.worldSpaceId == 'sys::default' then
        return 8192
    end
    return 4096
end

local function getTeleportTarget(cell)
    if cell.isExterior then
        local cellSize = getExteriorCellSize(cell)
        return util.vector3((cell.gridX + 0.5) * cellSize, (cell.gridY + 0.5) * cellSize, 0), {onGround = true}
    end
    for _, v in ipairs(cell:getAll(types.Door)) do -- luacheck: ignore 512 (first object only)
        print('Using Door as teleport target', v)
        return types.Door.destPosition(v), types.Door.destRotation(v)
    end
    for _, v in ipairs(cell:getAll(types.ESM4Door)) do -- luacheck: ignore 512 (first object only)
        print('Using ESM4Door as teleport target', v)
        local rotation = types.ESM4Door.destRotation(v)
        if tostring(rotation.x) == "nan" then
            error('rotation.x is nan')
        end
        if tostring(rotation.y) == "nan" then
            error('rotation.y is nan')
        end
        if tostring(rotation.z) == "nan" then
            error('rotation.z is nan')
        end
        return types.ESM4Door.destPosition(v), rotation
    end
    for _, v in ipairs(cell:getAll()) do -- luacheck: ignore 512 (first object only)
        print('Using object as teleport target', v)
        return v.position, v.rotation
    end
    print('Teleport target is not found for cell', cell)
    return util.vector3(0, 0, 0), util.vector3(0, 0, 0)
end

local tests = {
    {'Visit all cells', function()
        local count = 0
        for _, cell in ipairs(world.cells) do
            if not cell.isExterior then
                local position, rotation = getTeleportTarget(cell)
                print('Teleporting to', cell, position, rotation)
                player:teleport(cell, position, rotation)
                coroutine.yield()
                count = count + 1
            end
        end
        print('Visited', count, 'cells')
    end},
}

return {
    engineHandlers = {
        onUpdate = testing.testRunner(tests),
        onPlayerAdded = function(p) player = p end,
    },
    eventHandlers = testing.eventHandlers,
}
