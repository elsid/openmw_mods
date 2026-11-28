local core = require('openmw.core')
local input = require('openmw.input')
local self = require('openmw.self')
local types = require('openmw.types')
local util = require('openmw.util')
local common = require('common')

local started = false

local function rotate90DegreesByZ(vector)
    return util.vector2(-vector.y, vector.x)
end

local function getRotationAngle(value)
    -- for compatibility with 0.48
    return value.z or value:getYaw()
end

local function streerTo(target)
    self.controls.jump = false
    self.controls.run = true
    self.controls.sideMovement = 0
    local direction = target - self.position
    local targetAngle = math.atan2(direction.x, direction.y)
    local diffAngle = util.normalizeAngle(targetAngle - getRotationAngle(self.rotation))
    local maxYawChange = 0.05
    self.controls.yawChange = util.clamp(diffAngle, -maxYawChange, maxYawChange)
    if math.abs(diffAngle) <= maxYawChange and direction:length() > 0 then
        self.controls.movement = 1
    else
        self.controls.movement = 0
    end
end

local function toCellCenterPosition(x, y, z, cellSize)
    return util.vector3((x + 0.5) * cellSize, (y + 0.5) * cellSize, z)
end

local function toCellLocation(position, cellSize)
    return util.vector2(math.floor(position.x / cellSize), math.floor(position.y / cellSize))
end

local function moveAcrossExteriorWorld()
    local start = self.position
    local initialAngle = getRotationAngle(self.rotation)
    local pauseDuration = 10
    local moveDuration = 60

    local firstPauseEndTime = core.getSimulationTime() + pauseDuration
    local firstPrinted = false

    while core.getSimulationTime() < firstPauseEndTime do
        coroutine.yield()
        if not firstPrinted then
            print('first_pause')
            firstPrinted = true
        end
    end

    local cellSize = 8192
    local currentCell = toCellLocation(self.position, cellSize)
    local cellDirection = util.vector2(0, 1)
    local visitedCells = {}
    visitedCells[tostring(currentCell)] = true
    types.Actor.stats.attributes.speed(self).base = 4096
    local moveEndTimeTime = core.getSimulationTime() + moveDuration
    while core.getSimulationTime() < moveEndTimeTime do
        local nextCell = currentCell + cellDirection
        local target = toCellCenterPosition(nextCell.x, nextCell.y, self.position.z, cellSize)
        while toCellLocation(self.position, cellSize) ~= nextCell and (target - self.position):length() > 2048 do
            streerTo(target)
            coroutine.yield()
        end
        visitedCells[tostring(nextCell)] = true
        currentCell = nextCell
        local newDirection = rotate90DegreesByZ(cellDirection)
        if visitedCells[tostring(currentCell + newDirection)] ~= true then
            cellDirection = newDirection
        end
    end

    while true do
        local distance = (start - self.position):length()
        if distance <= 16 then
            break
        end
        if types.Actor.stats.attributes.speed(self).base > distance then
            types.Actor.stats.attributes.speed(self).base = distance
        end
        streerTo(start)
        coroutine.yield()
    end

    local secondPauseEndTime = core.getSimulationTime() + 2 * pauseDuration
    local secondPrinted = false

    while core.getSimulationTime() < secondPauseEndTime do
        local diffAngle = util.normalizeAngle(initialAngle - getRotationAngle(self.rotation))
        local maxYawChange = 0.05
        local yawChange = util.clamp(diffAngle, -maxYawChange, maxYawChange)
        self.controls.yawChange = yawChange
        coroutine.yield()
        if not secondPrinted and math.abs(yawChange) < maxYawChange then
            print('second_pause')
            secondPrinted = true
        end
    end

    core.quit()
end

local function startMoveAcrossExteriorWorld()
    input.setControlSwitch(input.CONTROL_SWITCH.Fighting, false)
    input.setControlSwitch(input.CONTROL_SWITCH.Jumping, false)
    input.setControlSwitch(input.CONTROL_SWITCH.Looking, false)
    input.setControlSwitch(input.CONTROL_SWITCH.Magic, false)
    input.setControlSwitch(input.CONTROL_SWITCH.VanityMode, false)
    input.setControlSwitch(input.CONTROL_SWITCH.ViewMode, false)

    started = true
end

local function setUpMoveAcrossExteriorWorld()
    local impl = common.makeCoroutineWithErrorReporting(moveAcrossExteriorWorld)
    return function()
        if started then
            impl()
        end
    end
end

return {
    engineHandlers = {
        onFrame = setUpMoveAcrossExteriorWorld(),
    },
    eventHandlers = {
        startMoveAcrossExteriorWorld = startMoveAcrossExteriorWorld,
    },
}
