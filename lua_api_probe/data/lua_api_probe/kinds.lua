-- Every function of a types package called on an object of every kind: one placed object
-- of each type the content has records of, a dead creature, a disabled item, an item in a container, an item in an
-- actor's inventory, the player and a removed object. Run from a global cell:
-- return require('lua_api_probe.kinds').run(probe, 'Actor')
-- An error is the expected answer for a kind the package doesn't handle; the cell notes each call that returns
-- without one on an object that is not an instance of the package.
local types = require('openmw.types')
local util = require('openmw.util')
local world = require('openmw.world')
local common = require('lua_api_probe.common')

local M = {}

local placed = {
    'Activator', 'Apparatus', 'Armor', 'Book', 'Clothing', 'Container', 'Creature', 'Door', 'Ingredient', 'Light',
    'Lockpick', 'Miscellaneous', 'NPC', 'Potion', 'Probe', 'Repair', 'Static', 'Weapon',
}

local function firstRecordId(typeName)
    local records = types[typeName].records
    for i = 1, #records do
        -- An object of the record 'player' gets the player's scripts and Lua type.
        if records[i].id ~= 'player' then
            return records[i].id
        end
    end
end

local function makeSubjects(probe)
    local player = probe.player
    local subjects = {}
    local function place(name, recordId, offset)
        local object = world.createObject(recordId)
        object:teleport(player.cell, player.position + offset)
        table.insert(subjects, { name = name, object = object })
        return object
    end
    for i, typeName in ipairs(placed) do
        local recordId = firstRecordId(typeName)
        if recordId ~= nil then
            place(typeName, recordId, util.vector3(100 + 40 * i, 0, 0))
        end
    end
    local creature = firstRecordId('Creature')
    if creature ~= nil then
        local dead = place('dead Creature', creature, util.vector3(0, -200, 0))
        dead:addScript('lua_api_probe/kill_self.lua')
    end
    local disabled = place('disabled Weapon', common.weaponId(), util.vector3(0, 100, 0))
    disabled.enabled = false
    local container = firstRecordId('Container')
    if container ~= nil then
        local chest = world.createObject(container)
        chest:teleport(player.cell, player.position + util.vector3(0, 200, 0))
        local item = world.createObject(common.weaponId())
        item:moveInto(types.Container.inventory(chest))
        table.insert(subjects, { name = 'Weapon in a container', object = item })
    end
    local carried = world.createObject(common.weaponId())
    carried:moveInto(types.Actor.inventory(player))
    table.insert(subjects, { name = 'Weapon in the inventory', object = carried })
    table.insert(subjects, { name = 'player', object = player })
    local removed = place('removed Weapon', common.weaponId(), util.vector3(0, 300, 0))
    probe.frames(3)
    removed:remove()
    probe.frames(3)
    return subjects
end

local function isInstance(package, object)
    local ok, result = pcall(package.objectIsInstance, object)
    return ok and result
end

function M.run(probe, packageName)
    local package = types[packageName]
    local subjects = makeSubjects(probe)
    local names = {}
    for name, value in pairs(package) do
        if type(value) == 'function' and name ~= 'objectIsInstance' and name ~= 'createRecordDraft' then
            table.insert(names, name)
        end
    end
    table.sort(names)
    local calls = 0
    local accepted = 0
    for _, name in ipairs(names) do
        local accepting = {}
        for _, subject in ipairs(subjects) do
            calls = calls + 1
            local ok, result = pcall(package[name], subject.object)
            if ok and not isInstance(package, subject.object) then
                local text = common.oneLine(result)
                -- An inventory of an object that has none: use it.
                if text:match('^Inventory%[') then
                    local used, value = pcall(function()
                        return string.format('%d items, resolved %s', #result:getAll(), tostring(result:isResolved()))
                    end)
                    text = text .. ': ' .. common.oneLine(used and value or ('error: ' .. tostring(value)))
                end
                table.insert(accepting, string.format('%s (%s)', subject.name, text))
            end
        end
        if #accepting > 0 then
            accepted = accepted + #accepting
            probe.note(string.format('types.%s.%s accepts %s', packageName, name, table.concat(accepting, ', ')))
        end
        -- Let deferred actions of the calls apply.
        probe.frames(1)
    end
    probe.frames(5)
    return string.format('%d functions, %d subjects, %d calls, %d accepted on objects of another kind', #names,
        #subjects, calls, accepted)
end

return M
