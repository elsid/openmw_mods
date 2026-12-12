-- Named changes of the session that a menu cell can make in the global or player context: what a new game or a load
-- should not keep.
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
    removeSelectedSpell = function(self)
        local types = require('openmw.types')
        local id = firstSpell()
        types.Actor.spells(self):add(id)
        types.Actor.setSelectedSpell(self, id)
        types.Actor.spells(self):remove(id)
    end,
}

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
        local dagger = inventoryItem(self, 'basic_dagger1h')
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
        local dagger = inventoryItem(self, 'basic_dagger1h')
        require('openmw.core').sendGlobalEvent('UseItem', { object = dagger, actor = self })
    end,
}

return M
