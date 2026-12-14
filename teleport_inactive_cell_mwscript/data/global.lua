local storage = require('openmw.storage')
local types = require('openmw.types')
local util = require('openmw.util')
local world = require('openmw.world')

local recordId = 'hub_weatherstone'
local farCell = { x = 40, y = 40 }
local cellSize = 8192
local framesToWait = 30

local section = storage.globalSection('TeleportInactiveCellMwscript')

local far
local near
local frames = 0

local function isRunning(object)
    local script = world.mwscript.getLocalScript(object)
    return script ~= nil and script.isRunning
end

local function check()
    local farRunning = isRunning(far)
    local nearRunning = isRunning(near)
    print(string.format('CHECK: after %d frames: the script of the object in exterior cell (%d, %d) running: %s, '
        .. 'next to the player: %s', framesToWait, farCell.x, farCell.y, farRunning, nearRunning))
    if not nearRunning then
        return 'FAIL: the script of the object next to the player does not run either, the check tells nothing'
    elseif farRunning then
        return string.format('FAIL: the script of the object teleported into the inactive exterior cell (%d, %d) runs',
            farCell.x, farCell.y)
    end
    return 'OK: only the script of the object in an active cell runs'
end

return {
    engineHandlers = {
        onUpdate = function()
            local player = world.players[1]
            if player == nil or frames > framesToWait then
                return
            end
            if far == nil then
                far = world.createObject(recordId, 1)
                far:teleport(world.getExteriorCell(farCell.x, farCell.y),
                    util.vector3((farCell.x + 0.5) * cellSize, (farCell.y + 0.5) * cellSize, 0))
                near = world.createObject(recordId, 1)
                near:teleport(player.cell, player.position + util.vector3(100, 0, 0))
                print(string.format('CHECK: %s (mwscript %s) teleported into exterior cell (%d, %d) and next to the '
                    .. 'player in %s', recordId, types.Activator.record(recordId).mwscript, farCell.x, farCell.y,
                    player.cell.name))
                return
            end
            frames = frames + 1
            if frames == framesToWait then
                section:set('result', check())
            end
        end,
    },
}
