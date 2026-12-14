local storage = require('openmw.storage')
local types = require('openmw.types')
local util = require('openmw.util')
local world = require('openmw.world')

local cellName = 'Corprusarium Bowels'
local creatureId = 'yagrum bagarn'
local npcId = 'uupse fyr'
local npcAway = 200
local secondsToTravel = 10
local minDistance = 50

local step = 'start'
local elapsed = 0
local creature
local npc
local creatureStart
local npcStart

local function find(cell, type, recordId)
    for _, object in ipairs(cell:getAll(type)) do
        if object.recordId == recordId then
            return object
        end
    end
    error(string.format('no %s in %s', recordId, cell.name))
end

local function entrance(cell)
    for _, door in ipairs(cell:getAll(types.Door)) do
        local outside = types.Door.destCell(door)
        if outside then
            for _, back in ipairs(outside:getAll(types.Door)) do
                local inside = types.Door.destCell(back)
                if inside and inside.name == cell.name then
                    return types.Door.destPosition(back)
                end
            end
        end
    end
    error(string.format('no door leads into %s', cell.name))
end

local function result()
    local creatureMoved = (creature.position - creatureStart):length()
    local npcMoved = (npc.position - npcStart):length()
    print(string.format('CHECK: in %d s %s moved %.1f units, %s moved %.1f units', secondsToTravel, creatureId,
        creatureMoved, npcId, npcMoved))
    if npcMoved < minDistance then
        return string.format('FAIL: the control %s did not move either, the check tells nothing', npcId)
    elseif creatureMoved < minDistance then
        return string.format('FAIL: %s, which has no walk animation, did not move with a travel package', creatureId)
    end
    return string.format('OK: %s moved with a travel package', creatureId)
end

return {
    engineHandlers = {
        onUpdate = function(dt)
            local player = world.players[1]
            if player == nil or step == 'done' then
                return
            end
            elapsed = elapsed + dt
            if step == 'start' then
                local cell = world.getCellByName(cellName)
                player:teleport(cell, entrance(cell))
                step = 'teleported'
                elapsed = 0
            elseif step == 'teleported' and elapsed > 2 then
                local cell = world.getCellByName(cellName)
                creature = find(cell, types.Creature, creatureId)
                npc = find(cell, types.NPC, npcId)
                creatureStart = creature.position
                npcStart = npc.position
                local away = npcStart - creatureStart
                away = util.vector3(away.x, away.y, 0):normalize() * npcAway
                creature:addScript('travel.lua', { destination = npcStart })
                npc:addScript('travel.lua', { destination = npcStart + away })
                print(string.format('CHECK: %s at %s travels to where %s stands, %.1f units away; %s travels %d '
                    .. 'units further away', creatureId, tostring(creatureStart), npcId,
                    (npcStart - creatureStart):length(), npcId, npcAway))
                step = 'travelling'
                elapsed = 0
            elseif step == 'travelling' and elapsed > secondsToTravel then
                storage.globalSection('CreatureWithoutWalkAnimation'):set('result', result())
                step = 'done'
            end
        end,
    },
}
