-- Named changes of the session that a menu cell can make in the global or player context: what a new game or a load
-- should not keep.
local common = require('lua_api_probe.common')

local M = {}

-- The spell global.lua creates with the NPC (spawnNpc).
local function firstSpell()
    return require('openmw.storage').globalSection('LuaApiProbe'):get('spell')
end

local function inventoryItem(self, recordId)
    return require('openmw.types').Actor.inventory(self):find(recordId)
end


M.global = {
    pause = function()
        require('openmw.world').pause('probe')
    end,
    gameTimeScale = function()
        require('openmw.world').setGameTimeScale(123)
    end,
    simulationTimeScale = function()
        require('openmw.world').setSimulationTimeScale(2)
    end,
    controlSwitches = function(player)
        local types = require('openmw.types')
        for _, switch in pairs(types.Player.CONTROL_SWITCH) do
            types.Player.setControlSwitch(player, switch, false)
        end
    end,
    teleporting = function(player)
        require('openmw.types').Player.setTeleportingEnabled(player, false)
    end,
    crimeLevel = function(player)
        require('openmw.types').Player.setCrimeLevel(player, 1000)
    end,
    weatherRecords = function()
        for _, record in ipairs(require('openmw.core').weather.records) do
            record.windSpeed = 7
            record.cloudSpeed = 7
            record.rainSpeed = 7
            record.thunderFrequency = 7
        end
    end,
    changeWeather = function(player)
        local core = require('openmw.core')
        local records = core.weather.records
        local region = player.cell.region
        if region == nil or region == '' then
            local first = core.regions.records[1]
            region = first and first.id
        end
        core.weather.changeWeather(region, records[#records])
    end,
    teleportPlayer = function(player)
        player:teleport(player.cell, player.position + require('openmw.util').vector3(10, 0, 0))
    end,
    -- Calls made inside onSave, and inside onLoad after the load (globalOnLoad).
    callsInOnSave = function(_, hooks)
        hooks.onSave = function()
            M.globalCalls(require('openmw.world').players[1])
        end
    end,
    callsInOnLoad = function(_, hooks)
        hooks.onLoad = 'calls'
    end,
    -- Every timer kind with zero delay while the world is paused (#9396), counted by timersWhilePausedResult.
    timersWhilePaused = function(_, _, kept)
        local async = require('openmw.async')
        local world = require('openmw.world')
        kept.fired = {}
        local function count(name)
            return function()
                kept.fired[name] = (kept.fired[name] or 0) + 1
            end
        end
        world.pause('probe')
        async:newUnsavableSimulationTimer(0, count('simulation'))
        async:newUnsavableGameTimer(0, count('game'))
        async:newUnsavableRealTimeTimer(0, count('real'))
    end,
    timersWhilePausedResult = function(_, _, kept)
        local parts = {}
        for name, n in pairs(kept.fired or {}) do
            table.insert(parts, name .. '=' .. n)
        end
        table.sort(parts)
        require('openmw.world').unpause('probe')
        return table.concat(parts, ' ')
    end,
    -- A handler that removes the object being activated.
    removeOnActivate = function(_, hooks)
        hooks.onActivate = function(object)
            object:remove()
        end
    end,
    activateNewDagger = function(player, _, kept)
        local util = require('openmw.util')
        local o = require('openmw.world').createObject(common.weaponId())
        o:teleport(player.cell, player.position + util.vector3(0, 50, 0))
        kept.dagger = o
    end,
    activateKeptDagger = function(player, _, kept)
        kept.dagger:activateBy(player)
    end,
    daggerCount = function(player, _, kept)
        local types = require('openmw.types')
        return string.format('inventory %d, kept %s', types.Actor.inventory(player):countOf(common.weaponId()),
            kept.dagger and tostring(kept.dagger:isValid() and kept.dagger.count))
    end,
    removeNpcScript = function()
        local world = require('openmw.world')
        for _, actor in ipairs(world.activeActors) do
            if actor:hasScript('lua_api_probe/local.lua') then
                actor:removeScript('lua_api_probe/local.lua')
            end
        end
    end,
    -- A reference in a cell the player has not visited, changed, then read after a save and a load (#9475).
    changeUnvisitedReference = function(player, _, kept)
        for _, cell in ipairs(require('openmw.world').cells) do
            if cell ~= player.cell then
                for _, object in ipairs(cell:getAll()) do
                    if object.count > 0 then
                        object.enabled = false
                        object:setScale(2)
                        kept.unvisited = object
                        return cell.name .. ' ' .. object.recordId
                    end
                end
            end
        end
        return 'no object in another cell'
    end,
    readUnvisitedReference = function(_, _, kept)
        local o = kept.unvisited
        if o == nil then
            return 'nothing kept'
        end
        return string.format('enabled %s, scale %s, valid %s', tostring(o.enabled), tostring(o.scale),
            tostring(o:isValid()))
    end,
    onLoadResult = function(_, _, kept)
        return kept.onLoadResult
    end,
    -- Morrowind content: a filled soul gem used from the inventory.
    useFilledSoulGem = function(player, _, kept)
        local world = require('openmw.world')
        local types = require('openmw.types')
        local gem = world.createObject('Misc_SoulGem_Petty')
        types.Item.itemData(gem).soul = 'mudcrab'
        gem:moveInto(types.Actor.inventory(player))
        kept.gem = gem
        kept.useGem = true
    end,
    useKeptGem = function(player, _, kept)
        require('openmw.core').sendGlobalEvent('UseItem', { object = kept.gem, actor = player })
    end,
    filledSoulGemInWorld = function(player)
        local world = require('openmw.world')
        local types = require('openmw.types')
        local gem = world.createObject('Misc_SoulGem_Petty')
        types.Item.itemData(gem).soul = 'mudcrab'
        gem:teleport(player.cell, player.position + require('openmw.util').vector3(0, 60, 0))
        return gem.recordId
    end,
    -- Morrowind content: setFactionRank of an NPC on its own faction.
    factionRankOfNewNpc = function(player)
        local world = require('openmw.world')
        local types = require('openmw.types')
        for _, record in ipairs(types.NPC.records) do
            if record.primaryFaction ~= nil and record.primaryFaction ~= '' then
                local npc = world.createObject(record.id)
                npc:teleport(player.cell, player.position + require('openmw.util').vector3(0, 300, 0))
                local before = types.NPC.getFactionRank(npc, record.primaryFaction)
                local ok, err = pcall(types.NPC.setFactionRank, npc, record.primaryFaction, 1)
                return string.format('%s in %s rank %s: %s', record.id, record.primaryFaction, tostring(before),
                    ok and 'set' or tostring(err))
            end
        end
        return 'no NPC with a faction'
    end,
    mwscriptGlobals = function(player)
        local variables = require('openmw.world').mwscript.getGlobalVariables(player)
        for name in pairs(variables) do
            variables[name] = 77
        end
    end,
}

M.player = {
    cameraMode = function()
        local camera = require('openmw.camera')
        camera.setMode(camera.MODE.ThirdPerson, true)
    end,
    cameraSettings = function()
        local camera = require('openmw.camera')
        camera.setFieldOfView(1.5)
        camera.setViewDistance(1234)
        camera.setExtraPitch(0.3)
        camera.setExtraYaw(0.3)
        camera.setExtraRoll(0.3)
        camera.setFirstPersonOffset(require('openmw.util').vector3(1, 2, 3))
        camera.setFocalPreferredOffset(require('openmw.util').vector2(5, 5))
        camera.setFocalTransitionSpeed(3)
        camera.setPreferredThirdPersonDistance(500)
        camera.setCollisionType(0)
    end,
    godMode = function()
        require('openmw.debug').toggleGodMode()
    end,
    ai = function()
        require('openmw.debug').toggleAI()
    end,
    collision = function()
        require('openmw.debug').toggleCollision()
    end,
    mwscript = function()
        require('openmw.debug').toggleMWScript()
    end,
    renderMode = function()
        local debug = require('openmw.debug')
        debug.toggleRenderMode(debug.RENDER_MODE.Wireframe)
    end,
    hud = function()
        require('openmw.ui')._setHudVisibility(false)
    end,
    uiMode = function()
        require('openmw.ui')._setUiModeStack({ 'Journal' })
    end,
    consoleMode = function()
        require('openmw.ui').setConsoleMode('lua')
    end,
    cursor = function()
        local ui = require('openmw.ui')
        ui.setCursorVisible(false)
    end,
    inputControlSwitches = function()
        local input = require('openmw.input')
        for _, switch in pairs(input.CONTROL_SWITCH) do
            input.setControlSwitch(switch, false)
        end
    end,
    animationQueue = function(self)
        require('openmw.animation').playQueued(self, 'idle2', { loops = 1000000 })
    end,
    selectedSpellState = function(self)
        local types = require('openmw.types')
        local selected = types.Actor.getSelectedSpell(self)
        if selected == nil then
            return 'nothing selected'
        end
        local known = types.Actor.spells(self)[selected.id] ~= nil
        return string.format('selected %s, known %s', selected.id, tostring(known))
    end,
    healthWrongType = function(self)
        local ok, err = pcall(function()
            require('openmw.types').Actor.stats.dynamic.health(self).current = 'x'
        end)
        return tostring(ok) .. ' ' .. tostring(err)
    end,
    health50 = function(self)
        require('openmw.types').Actor.stats.dynamic.health(self).current = 50
    end,
    uiCreateOnTeleport = function(_, hooks)
        hooks.onTeleported = function()
            local ui = require('openmw.ui')
            ui.create({ layer = 'Windows', type = ui.TYPE.Text, props = { text = 'teleported' } })
        end
    end,
    healthOnTeleport = function(self, hooks)
        hooks.onTeleported = function()
            require('openmw.types').Actor.stats.dynamic.health(self).current = 40
        end
    end,
    -- UI modes that need a target, opened on the probe NPC or a gem in the world.
    serviceModesOnNpc = function()
        local I = require('openmw.interfaces')
        local npc
        for _, actor in ipairs(require('openmw.nearby').actors) do
            if actor.type.record(actor).name == 'Probe NPC' then
                npc = actor
            end
        end
        if npc == nil then
            return 'no probe NPC'
        end
        local results = {}
        for _, mode in ipairs({ 'Barter', 'Training', 'Travel', 'SpellBuying', 'SpellCreation', 'MerchantRepair',
            'Companion', 'Container', 'Dialogue', 'Enchanting', 'Rest' }) do
            local ok, err = pcall(I.UI.addMode, mode, { target = npc })
            table.insert(results, mode .. (ok and '' or (': ' .. tostring(err))))
        end
        return table.concat(results, ', ')
    end,
    rechargeOnWorldGem = function()
        local gem
        for _, item in ipairs(require('openmw.nearby').items) do
            if item.recordId == 'misc_soulgem_petty' then
                gem = item
            end
        end
        if gem == nil then
            return 'no gem'
        end
        local ok, err = pcall(require('openmw.interfaces').UI.addMode, 'Recharge', { target = gem })
        return ok and 'opened' or tostring(err)
    end,
    dialogueWithoutTarget = function()
        local ok, err = pcall(require('openmw.interfaces').UI.setMode, 'Dialogue')
        return ok and 'set' or tostring(err)
    end,
    uiModeStack = function()
        return table.concat(require('openmw.ui')._getUiModeStack(), ' ')
    end,
    closeModes = function()
        require('openmw.interfaces').UI.setMode()
    end,
    removeSelectedSpell = function(self)
        local types = require('openmw.types')
        local id = firstSpell()
        types.Actor.spells(self):add(id)
        types.Actor.setSelectedSpell(self, id)
        types.Actor.spells(self):remove(id)
    end,
}

-- What global.lua runs after a load when a change asked for it.
M.globalOnLoad = {
    calls = function(player)
        M.globalCalls(player)
    end,
}

-- Valid calls of the global context that change the world, for engine handlers that run inside a save or a load.
function M.globalCalls(player)
    local world = require('openmw.world')
    local types = require('openmw.types')
    local util = require('openmw.util')
    local core = require('openmw.core')
    local results = {}
    local function call(name, f)
        local ok, err = pcall(f)
        table.insert(results, name .. (ok and '' or (': ' .. tostring(err))))
    end
    call('createObject', function()
        world.createObject(common.weaponId()):teleport(player.cell, player.position + util.vector3(0, 60, 0))
    end)
    call('moveInto', function()
        world.createObject(common.weaponId()):moveInto(types.Actor.inventory(player))
    end)
    call('remove', function()
        local o = world.createObject(common.weaponId())
        o:teleport(player.cell, player.position)
        o:remove()
    end)
    call('teleportPlayer', function()
        player:teleport(player.cell, player.position + util.vector3(5, 0, 0))
    end)
    call('pause', function()
        world.pause('probe handler')
        world.unpause('probe handler')
    end)
    call('timeScale', function()
        world.setGameTimeScale(world.getGameTimeScale())
    end)
    call('createRecord', function()
        world.createRecord(core.magic.spells.createRecordDraft({ name = 'Probe handler spell', cost = 1 }))
    end)
    call('events', function()
        core.sendGlobalEvent('probeNothing', {})
        player:sendEvent('probeNothing', {})
    end)
    call('landQueries', function()
        for x = 100, 700 do
            pcall(core.land.getHeightAt, util.vector3(0, 0, 0), string.format('Esm3ExteriorCell:%d:0', x))
        end
    end)
    return table.concat(results, ', ')
end

-- Values an NPC script returns from onSave, by name.
M.savedValues = {
    nested = function()
        return { a = { b = { c = { 1, 2, 3 } } }, d = 'x' }
    end,
    nan = function()
        return { value = 0 / 0, inf = 1 / 0 }
    end,
    deep = function()
        local root = {}
        local node = root
        for _ = 1, 300 do
            node.child = {}
            node = node.child
        end
        return root
    end,
    cyclic = function()
        local t = {}
        t.self = t
        return t
    end,
    nearbyObject = function()
        return { object = require('openmw.nearby').items[1] }
    end,
    vector = function()
        return { v = require('openmw.util').vector3(1, 2, 3) }
    end,
    longString = function()
        return { s = string.rep('x', 10 * 1024 * 1024) }
    end,
    callback = function()
        return { f = require('openmw.async'):callback(function() end) }
    end,
}

local function describe(value, depth)
    depth = depth or 0
    if type(value) ~= 'table' then
        local text = tostring(value)
        return #text > 40 and (text:sub(1, 40) .. '...(' .. #text .. ')') or text
    end
    if depth > 3 then
        return '{...}'
    end
    local parts = {}
    for k, v in pairs(value) do
        table.insert(parts, tostring(k) .. '=' .. describe(v, depth + 1))
    end
    table.sort(parts)
    return '{' .. table.concat(parts, ',') .. '}'
end

-- Actions on an NPC, run by its local script (local.lua) for subject cells. Each returns
-- what it did or read.
M.npc = {
    selectSpell = function(self)
        local types = require('openmw.types')
        local id = firstSpell()
        types.Actor.spells(self):add(id)
        types.Actor.setSelectedSpell(self, id)
        return id
    end,
    clearSelectedCastable = function(self)
        require('openmw.types').Actor.clearSelectedCastable(self)
    end,
    stanceSpell = function(self)
        local types = require('openmw.types')
        types.Actor.setStance(self, types.Actor.STANCE.Spell)
    end,
    stanceWeapon = function(self)
        local types = require('openmw.types')
        types.Actor.setStance(self, types.Actor.STANCE.Weapon)
    end,
    equipDagger = function(self)
        local types = require('openmw.types')
        local dagger = inventoryItem(self, common.weaponId())
        types.Actor.setEquipment(self, { [types.Actor.EQUIPMENT_SLOT.CarriedRight] = dagger })
    end,
    unequipAll = function(self)
        require('openmw.types').Actor.setEquipment(self, {})
    end,
    spellsAddRemove = function(self)
        local spells = require('openmw.types').Actor.spells(self)
        local id = firstSpell()
        spells:add(id)
        spells:remove(id)
        return id
    end,
    spellsClear = function(self)
        require('openmw.types').Actor.spells(self):clear()
    end,
    activeSpellsAdd = function(self)
        require('openmw.types').Actor.activeSpells(self):add({ id = firstSpell(), effects = { 0 } })
    end,
    activeEffectsModify = function(self)
        require('openmw.types').Actor.activeEffects(self):modify(10, 'fortifyhealth')
    end,
    healthZero = function(self)
        require('openmw.types').Actor.stats.dynamic.health(self).current = 0
    end,
    magickaZero = function(self)
        require('openmw.types').Actor.stats.dynamic.magicka(self).current = 0
    end,
    attribute = function(self)
        require('openmw.types').Actor.stats.attributes.strength(self).base = 100
    end,
    skill = function(self)
        require('openmw.types').NPC.stats.skills.longblade(self).base = 100
    end,
    level = function(self)
        require('openmw.types').Actor.stats.level(self).current = 10
    end,
    barterGold = function(self)
        require('openmw.types').Actor.setBarterGold(self, 1000)
    end,
    knockedDown = function(self)
        require('openmw.types').Actor.setKnockedDown(self, true)
    end,
    hitRecovery = function(self)
        require('openmw.types').Actor.setHitRecovery(self, true)
    end,
    aiCombatPlayer = function()
        local player = require('openmw.nearby').players[1]
        require('openmw.interfaces').AI.startPackage({ type = 'Combat', target = player })
    end,
    aiFollowPlayer = function()
        local player = require('openmw.nearby').players[1]
        require('openmw.interfaces').AI.startPackage({ type = 'Follow', target = player })
    end,
    aiFollowContainer = function()
        local nearby = require('openmw.nearby')
        require('openmw.interfaces').AI.startPackage({ type = 'Follow', target = nearby.containers[1] })
        return nearby.containers[1] and nearby.containers[1].recordId
    end,
    aiEscortContainer = function(self)
        local nearby = require('openmw.nearby')
        require('openmw.interfaces').AI.startPackage({
            type = 'Escort',
            target = nearby.containers[1],
            destPosition = self.position,
            duration = 1000,
        })
    end,
    addTopicForPlayer = function()
        local core = require('openmw.core')
        local topic = core.dialogue.topic.records[1]
        require('openmw.types').Player.addTopic(require('openmw.nearby').players[1], topic.id)
        return topic.id
    end,
    crimeLevelOfNpc = function(self)
        return require('openmw.types').Player.getCrimeLevel(self)
    end,
    animationQueue = function(self)
        require('openmw.animation').playQueued(self, 'idle2', { loops = 1000000 })
    end,
    interfaces = function()
        local names = {}
        for name in pairs(require('openmw.interfaces')) do
            table.insert(names, name)
        end
        table.sort(names)
        return table.concat(names, ' ')
    end,
    saveValue = function(_, name, hooks)
        local make = M.savedValues[name]
        hooks.onSave = function()
            return make()
        end
    end,
    loadedValue = function(_, _, hooks)
        return describe(hooks.loaded)
    end,
    timerThenScriptRemoved = function(self)
        require('openmw.async'):newUnsavableSimulationTimer(0.2, function()
            require('openmw.types').Actor.stats.dynamic.health(self).current = 10
        end)
    end,
    landQueriesOnSave = function(_, _, hooks)
        hooks.onSave = function()
            local core = require('openmw.core')
            local util = require('openmw.util')
            for x = 100, 700 do
                pcall(core.land.getHeightAt, util.vector3(0, 0, 0), string.format('Esm3ExteriorCell:%d:0', x))
            end
        end
    end,
    werewolf = function(self)
        require('openmw.types').NPC.setWerewolf(self, true)
    end,
    useDagger = function(self)
        local dagger = inventoryItem(self, common.weaponId())
        require('openmw.core').sendGlobalEvent('UseItem', { object = dagger, actor = self })
    end,
}

return M
