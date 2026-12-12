local core = require('openmw.core')
local types = require('openmw.types')
local world = require('openmw.world')
local changes = require('lua_api_probe.changes')
local common = require('lua_api_probe.common')
local snapshot = require('lua_api_probe.snapshot')

local runner = nil
local npc = nil
-- Values global cells and changes keep across a save and a load.
local kept = {}

-- Functions changes.global may set to run in engine handlers of this script.
local hooks = {}

local function frames(count)
    for _ = 1, count do
        coroutine.yield()
    end
end

-- Helpers a menu cell calls with probe.global(name, data); each returns a value that can be sent in an event.
local helpers = {
    createSpell = function()
        return world.createRecord(core.magic.spells.createRecordDraft({ name = 'Probe spell', cost = 1 })).id
    end,
    createEnchantment = function()
        return world.createRecord(core.magic.enchantments.createRecordDraft({
            type = core.magic.ENCHANTMENT_TYPE.CastOnce,
            cost = 1,
            charge = 100,
        })).id
    end,
    snapshot = function()
        return snapshot.global(world.players[1])
    end,
    playerHealth = function()
        return types.Actor.stats.dynamic.health(world.players[1]).current
    end,
    -- An NPC made like the player, with a dagger, local.lua and a spell, and a chest, next to the player; once per
    -- game.
    spawnNpc = function()
        if npc ~= nil and npc:isValid() then
            return false
        end
        local util = require('openmw.util')
        local player = world.players[1]
        -- Not the player's record: an object of the record 'player' gets the player's scripts and Lua type.
        local record = world.createRecord(types.NPC.createRecordDraft({
            template = types.NPC.record(player),
            name = 'Probe NPC',
        }))
        npc = world.createObject(record.id)
        npc:teleport(player.cell, player.position + util.vector3(0, 150, 0))
        world.createObject(common.weaponId()):moveInto(types.Actor.inventory(npc))
        npc:addScript('lua_api_probe/local.lua')
        local effect = core.magic.effects.records.fortifyhealth and 'fortifyhealth'
        for _, effectRecord in pairs(core.magic.effects.records) do
            effect = effect or effectRecord.id
        end
        local effects = {
            { id = effect, range = core.magic.RANGE.Self, magnitudeMin = 5, magnitudeMax = 5, duration = 60 },
        }
        local spell = world.createRecord(core.magic.spells.createRecordDraft({
            name = 'Probe spell',
            cost = 1,
            type = core.magic.SPELL_TYPE.Spell,
            effects = effects,
        }))
        require('openmw.storage').globalSection('LuaApiProbe'):set('spell', spell.id)
        world.createObject(common.containerId()):teleport(player.cell, player.position + util.vector3(150, 0, 0))
        return true
    end,
    change = function(name)
        local change = changes.global[name]
        if change == nil then
            error('unknown global change ' .. tostring(name))
        end
        return change(world.players[1], hooks, kept)
    end,
}

local function finish(data)
    types.Player.sendMenuEvent(world.players[1], 'probeCellFinished', data)
end

return {
    engineHandlers = {
        onSave = function()
            if hooks.onSave ~= nil then
                pcall(hooks.onSave)
            end
            return { npc = npc, kept = kept, onLoad = hooks.onLoad }
        end,
        onLoad = function(data)
            npc = data and data.npc
            kept = data and data.kept or {}
            local onLoad = data and data.onLoad and changes.globalOnLoad[data.onLoad]
            if onLoad ~= nil then
                local ok, err = pcall(onLoad, world.players[1], kept)
                kept.onLoadResult = ok and 'ran' or tostring(err)
            end
        end,
        onActivate = function(object, actor)
            if hooks.onActivate ~= nil then
                hooks.onActivate(object, actor)
            end
        end,
        onUpdate = function()
            if runner == nil then
                return
            end
            local ok, err = coroutine.resume(runner)
            if not ok then
                print('PROBE_ERROR', common.oneLine(err))
            end
            if coroutine.status(runner) == 'dead' then
                runner = nil
            end
        end,
    },
    eventHandlers = {
        probeRunCell = function(data)
            local cell = common.config.cells[data.index]
            if cell.context == 'player' then
                world.players[1]:sendEvent('probeRunCell', data)
                return
            end
            runner = coroutine.create(function()
                common.runCell(cell, { context = 'global', player = world.players[1], frames = frames })
                finish(data)
            end)
        end,
        probeCellFinished = finish,
        probePlayerHelperDone = function(result)
            types.Player.sendMenuEvent(world.players[1], 'probeGlobalHelperDone', result)
        end,
        probeGlobalHelper = function(data)
            if data.name:sub(1, 7) == 'player.' then
                world.players[1]:sendEvent('probePlayerHelper', data)
                return
            end
            if data.name:sub(1, 4) == 'npc.' then
                if npc == nil or not npc:isValid() then
                    types.Player.sendMenuEvent(world.players[1], 'probeGlobalHelperDone', {
                        token = data.token,
                        error = 'no NPC: call spawnNpc first',
                    })
                    return
                end
                npc:sendEvent('probeNpcHelper', data)
                return
            end
            local helper = helpers[data.name]
            local ok, value = false, 'unknown global helper ' .. tostring(data.name)
            if helper ~= nil then
                ok, value = pcall(helper, data.data)
            end
            local result = { token = data.token }
            if ok then
                result.value = value
            else
                result.error = common.oneLine(value)
            end
            types.Player.sendMenuEvent(world.players[1], 'probeGlobalHelperDone', result)
        end,
        probeKillPlayer = function()
            world.players[1]:sendEvent('probeKillPlayer')
        end,
        probeDumpSurface = function()
            common.dumpSurface('global')
            world.players[1]:sendEvent('probeDumpSurface')
        end,
        probeSurfaceDone = function()
            types.Player.sendMenuEvent(world.players[1], 'probeSurfaceDone', {})
        end,
    },
}
