local core = require('openmw.core')
local testing = require('testing_util')
local types = require('openmw.types')
local util = require('openmw.util')
local world = require('openmw.world')

local hasConfig, config = pcall(require, 'save_benchmark_config')
if not hasConfig then
    config = {}
end

local CELL_SIZE = 8192
-- Inside the map bounds the content file declares, away from the cells around the player.
local ORIGIN_X = -139
local ORIGIN_Y = -59
local WIDTH = 189
local OBJECTS_PER_CELL = 10
local PLAYER_AREA = 5
-- Objects placed or set up per frame. Every placed actor loads its scripts, which stay loaded for 50 frames and more,
-- so with the Lua memory limit of 256 MiB that integration_tests.py sets about 3900 and more fail; 3500 always passed.
local BATCH = config.batch or 3000
local QUEST_STAGES = 7
local TOPICS = 250
local JOURNAL_PER_UNIT = 76
local VICTIMS = 150
local STOLEN_OWNERS = 4
-- Entries of the per-object Lua state of actor.lua.
local ACTOR_MEMORY = 24
-- Objects with that state in the active cells. Scripts of objects outside them are unloaded after a few hundred frames
-- and a save copies their saved data without running onSave; these run it in every save.
local ACTIVE_SCRIPTED = 200
local TOPIC_NAMES = { 'latest rumors', 'little advice', 'little secret', 'someone in particular', 'specific place',
    'background', 'my trade', 'services', 'duties', 'orders' }
-- What the content file defines: map bounds and journal quests.
local MAP_MAX_Y = 34
local CONTENT_QUESTS = 800

-- A unit is about 1.01 MiB, the rest of a save about 0.11 MiB.
local SIZES = {
    { name = '1 MiB', k = 0.88 },
    { name = '4 MiB', k = 3.85 },
    { name = '16 MiB', k = 15.73 },
    { name = '64 MiB', k = 63.22 },
}

local WEAPONS = {
    'basic_axe1h',
    'basic_axe2h',
    'basic_dagger1h',
    'basic_halberd2h',
    'basic_hammer2h',
    'basic_mace1h',
    'basic_quarterstaff2h',
    'basic_sword1h',
    'basic_sword2h',
    'basic_throwingstar',
}

-- Objects per unit. Every type takes the median share of the cell records' bytes of saves of 4 MiB and more from
-- different players and mod lists; objects carry the kind of state real ones do.
local BASE = {
    { kind = 'npc', count = 244 },
    { kind = 'creature', count = 428 },
    { kind = 'containerSmall', count = 800 },
    { kind = 'containerItems', count = 50 },
    { kind = 'levelledCreature', count = 450 },
    { kind = 'activator', count = 280 },
    { kind = 'light', count = 90 },
    { kind = 'door', count = 35 },
    { kind = 'book', count = 21 },
    { kind = 'misc', count = 20 },
    { kind = 'weapon', count = 11 },
    { kind = 'armor', count = 15 },
    { kind = 'ingredient', count = 8 },
    { kind = 'potion', count = 7 },
    { kind = 'clothing', count = 6 },
    { kind = 'probe', count = 1 },
    { kind = 'static', count = 2 },
    { kind = 'apparatus', count = 2 },
    { kind = 'lockpick', count = 1 },
    { kind = 'repair', count = 1 },
}

local TYPES = {
    { name = 'npc', type = types.NPC },
    { name = 'creature', type = types.Creature },
    { name = 'container', type = types.Container },
    { name = 'levelledCreature', type = types.LevelledCreature },
    { name = 'activator', type = types.Activator },
    { name = 'light', type = types.Light },
    { name = 'door', type = types.Door },
    { name = 'book', type = types.Book },
    { name = 'misc', type = types.Miscellaneous },
    { name = 'weapon', type = types.Weapon },
    { name = 'armor', type = types.Armor },
    { name = 'ingredient', type = types.Ingredient },
    { name = 'potion', type = types.Potion },
    { name = 'clothing', type = types.Clothing },
    { name = 'probe', type = types.Probe },
    { name = 'static', type = types.Static },
    { name = 'apparatus', type = types.Apparatus },
    { name = 'lockpick', type = types.Lockpick },
    { name = 'repair', type = types.Repair },
}

-- Share of the generated cells the changing tests change before every save, a different part each time: between
-- consecutive saves of a real playthrough a median of 7 % of the cell bytes changed.
local CHANGED_CELL_SHARE = 0.07
local changeRound = 0

local pending = 0

-- teleport, moveInto and the like are applied after the script returns, so give the engine a frame now and then.
local function step(count)
    pending = pending + count
    if pending >= BATCH then
        pending = 0
        coroutine.yield()
    end
end

local function flush()
    pending = 0
    coroutine.yield()
    coroutine.yield()
end

local function cellCount(total)
    return math.ceil(total / OBJECTS_PER_CELL)
end

-- Grid cells in order, skipping the cells around the player start, which are active.
local function getCells(count)
    local cells = {}
    local index = 0
    while #cells < count do
        local x = ORIGIN_X + index % WIDTH
        local y = ORIGIN_Y + math.floor(index / WIDTH)
        if math.abs(x) > PLAYER_AREA or math.abs(y) > PLAYER_AREA then
            table.insert(cells, { x = x, y = y })
        end
        index = index + 1
    end
    return cells
end

local function position(cells, index)
    local cell = cells[math.floor(index / OBJECTS_PER_CELL) + 1]
    local i = index % OBJECTS_PER_CELL
    return util.vector3(
        (cell.x + 0.1) * CELL_SIZE + (i % 5) * 1500,
        (cell.y + 0.1) * CELL_SIZE + math.floor(i / 5) * 1500,
        0
    )
end

local function contentIds(prefix, count)
    local ids = {}
    for i = 1, count do
        ids[i] = string.format('save_benchmark_%s_%03d', prefix, i)
    end
    return ids
end

local function selfEffect(id, magnitude, duration)
    return {
        id = id,
        range = core.magic.RANGE.Self,
        magnitudeMin = magnitude,
        magnitudeMax = magnitude,
        duration = duration,
    }
end

local function createRecords(count, makeDraft)
    local ids = {}
    for i = 1, count do
        ids[i] = world.createRecord(makeDraft(i)).id
    end
    return ids
end

-- Records a player makes during the game: spells, enchantments, potions, enchanted items. Every other record comes from
-- the content file, as in a real game, so objects reference string ids.
-- Records with an mwscript must not be placed: Lua starts the script of an object placed in an inactive cell, and
-- thousands of running scripts slow down both the generation and every frame.
local function createPlayerRecords()
    local effect = core.magic.EFFECT_TYPE
    local ids = {}
    ids.spells = createRecords(5, function(i)
        return core.magic.spells.createRecordDraft({
            name = 'Benchmark spell ' .. i,
            type = core.magic.SPELL_TYPE.Spell,
            cost = 5 * i,
            effects = { selfEffect(effect.Feather, 10 * i, 3600), selfEffect(effect.Shield, i, 3600) },
        })
    end)
    ids.enchantments = createRecords(3, function(i)
        return core.magic.enchantments.createRecordDraft({
            type = core.magic.ENCHANTMENT_TYPE.CastOnUse,
            cost = 10,
            charge = 100 * i,
            effects = { selfEffect(effect.RestoreHealth, 5 * i, 10) },
        })
    end)
    ids.made = createRecords(2, function(i)
        return types.Potion.createRecordDraft({
            name = 'Brewed potion ' .. i,
            weight = 0.5,
            value = 20 * i,
            effects = { selfEffect(effect.RestoreHealth, 10 * i, 5) },
        })
    end)
    for i = 1, 2 do
        table.insert(
            ids.made,
            world.createRecord(types.Clothing.createRecordDraft({
                template = types.Clothing.record('save_benchmark_clothing_00' .. i),
                name = 'Enchanted clothing ' .. i,
                enchant = ids.enchantments[i],
                enchantCapacity = 50,
            })).id
        )
    end
    table.insert(
        ids.made,
        world.createRecord(types.Weapon.createRecordDraft({
            template = types.Weapon.record('basic_sword1h'),
            name = 'Enchanted sword',
            enchant = ids.enchantments[3],
        })).id
    )
    return ids
end

local function getIds()
    local ids = createPlayerRecords()
    ids.npc = contentIds('npc', 16)
    ids.creature = contentIds('creature', 16)
    ids.victim = contentIds('victim', VICTIMS)
    ids.container = contentIds('container', 16)
    ids.containerSmall = ids.container
    ids.containerItems = ids.container
    ids.levelledCreature = contentIds('levelled', 8)
    ids.activator = contentIds('activator', 8)
    ids.door = contentIds('door', 8)
    ids.light = contentIds('light', 8)
    ids.book = contentIds('book', 8)
    ids.misc = contentIds('misc', 8)
    ids.ingredient = contentIds('ingredient', 4)
    ids.potion = contentIds('potion', 4)
    ids.clothing = contentIds('clothing', 4)
    ids.probe = contentIds('probe', 1)
    ids.lockpick = contentIds('lockpick', 1)
    ids.repair = contentIds('repair', 1)
    ids.apparatus = contentIds('apparatus', 2)
    ids.weapon = WEAPONS
    ids.armor = { 'basic_shield' }
    ids.static = { 'hubenv_entryarch' }
    ids.items = {}
    ids.stealable = {}
    for _, kind in ipairs({ 'weapon', 'armor', 'book', 'misc', 'ingredient', 'potion', 'clothing', 'probe', 'lockpick',
        'repair', 'apparatus' }) do
        for _, id in ipairs(ids[kind]) do
            table.insert(ids.items, id)
            if kind ~= 'book' then
                table.insert(ids.stealable, id)
            end
        end
    end
    return ids
end

local function getCounts(k)
    local counts = {}
    local total = 0
    for _, entry in ipairs(BASE) do
        local count = math.floor(entry.count * k + 0.5)
        table.insert(counts, { kind = entry.kind, count = count })
        total = total + count
    end
    return counts, total
end

-- Interleaves the kinds so that every cell holds the same mix.
local function makeSequence(counts, total)
    local placed = {}
    for i = 1, #counts do
        placed[i] = 0
    end
    local sequence = {}
    for i = 1, total do
        local best = nil
        local bestLag = nil
        for j, entry in ipairs(counts) do
            local lag = entry.count * i / total - placed[j]
            if placed[j] < entry.count and (bestLag == nil or lag > bestLag) then
                best = j
                bestLag = lag
            end
        end
        placed[best] = placed[best] + 1
        sequence[i] = counts[best].kind
    end
    return sequence
end

local function giveItems(target, ids, first, count)
    for i = 0, count - 1 do
        world.createObject(ids[(first + i) % #ids + 1], 1):moveInto(target)
    end
    step(count)
end

-- What a Lua mod keeps per object, about 1 KB serialized.
local function scriptState(n)
    local memory = {}
    for i = 1, ACTOR_MEMORY do
        memory[i] = { t = n + i * 0.25, topic = TOPIC_NAMES[(n + i) % #TOPIC_NAMES + 1], n = (n * i) % 97 }
    end
    return { seen = n * 1.5, mood = 'calm', path = { n % 7, n % 11, n % 13 }, memory = memory }
end

-- Global scripts can't set equipment or dynamic stats, only a local script on the actor itself can.
local function setActorState(object, n, ids, items, spells, activeSpells)
    local Actor = types.Actor
    giveItems(object, ids.items, n, items)
    for i = 1, spells do
        Actor.spells(object):add(ids.spells[(n + i) % #ids.spells + 1])
    end
    if activeSpells then
        Actor.activeSpells(object):add({ id = ids.spells[n % #ids.spells + 1], effects = { 0, 1 } })
    end
    -- Actors that were once active carry the state of their local Lua scripts. Every script instance costs Lua memory,
    -- which the test runner limits, so only some do here, each with the state a Lua mod keeps per actor (about 1 KB
    -- serialized, the local script data then take about 4 % of the file, as in real saves with such a mod).
    if n % 20 == 0 then
        object:addScript('actor.lua', scriptState(n))
    end
end

local function setState(kind, object, n, ids)
    if kind == 'npc' then
        setActorState(object, n, ids, 7, 3, n % 5 == 0)
    elseif kind == 'creature' then
        local magic = n % 100 < 28
        setActorState(object, n, ids, 3, magic and 1 or 0, magic)
    elseif kind == 'containerSmall' then
        types.Container.inventory(object):resolve()
        if n % 100 < 35 then
            object:setScale(0.8 + (n % 5) * 0.1)
        end
        if n % 100 < 14 then
            object.owner.recordId = ids.npc[n % #ids.npc + 1]
        end
        if n % 10 == 0 then
            types.Lockable.lock(object, 10 + n % 90)
        end
    elseif kind == 'containerItems' then
        giveItems(object, WEAPONS, 0, #WEAPONS)
    elseif kind == 'activator' then
        if n % 100 < 30 then
            object:setScale(1.5)
        end
        if n % 100 >= 70 then
            object.enabled = false
        end
    elseif kind == 'door' then
        if n % 100 < 45 then
            types.Lockable.lock(object, 20 + n % 80)
        end
    elseif kind == 'light' or kind == 'weapon' or kind == 'probe' or kind == 'lockpick' or kind == 'repair' then
        if n % 100 < 70 then
            types.Item.itemData(object).condition = 5 + n % 20
        end
    elseif kind ~= 'levelledCreature' and kind ~= 'static' then
        if n % 100 < 40 then
            object.owner.recordId = ids.npc[n % #ids.npc + 1]
        end
    end
end

local function nearPlayer(player, i)
    local angle = i * 0.7
    local distance = 600 + (i % 10) * 60
    return player.position + util.vector3(math.cos(angle) * distance, math.sin(angle) * distance, 50)
end

-- Out of the camera's view: the renderer skins visible actors on the CPU, 150 of them cost about 80 ms per frame.
local function behindPlayer(player, i)
    local back = player.rotation * util.vector3(0, -1, 0)
    local angle = (i % 15 - 7) * 0.1
    local distance = 600 + math.floor(i / 15) * 60
    local direction = util.vector3(
        back.x * math.cos(angle) - back.y * math.sin(angle),
        back.x * math.sin(angle) + back.y * math.cos(angle),
        0
    ):normalize()
    return player.position + direction * distance + util.vector3(0, 0, 50)
end

-- Victims whose death animation is still running. A death is counted when its animation ends, and onUpdate removes
-- the victim in the frame isDeathFinished turns true.
local dying = {}

local function removeDeadVictims()
    for i = #dying, 1, -1 do
        -- A victim of a test that failed is gone after the next new game.
        if not dying[i]:isValid() then
            table.remove(dying, i)
        elseif types.Actor.isDeathFinished(dying[i]) then
            dying[i]:remove()
            table.remove(dying, i)
        end
    end
end

-- Death counts and stolen items need the actors and items in the active cells around the player. The victims die while
-- the rest of the state is generated, and finishKillAndSteal waits for the last death to be counted.
local function startKillAndSteal(ids, player)
    local victims = {}
    for i, id in ipairs(ids.victim) do
        local victim = world.createObject(id, 1)
        victim:teleport(player.cell, behindPlayer(player, i))
        victims[i] = victim
    end
    local stolen = {}
    for owner = 1, STOLEN_OWNERS do
        -- Activating a book opens it instead of taking it.
        for i, id in ipairs(ids.stealable) do
            local item = world.createObject(id, 1)
            item.owner.recordId = ids.npc[owner]
            item:teleport(player.cell, nearPlayer(player, owner * 100 + i))
            table.insert(stolen, item)
        end
    end
    flush()
    for _, victim in ipairs(victims) do
        victim:addScript('victim.lua')
    end
    for _, item in ipairs(stolen) do
        item:activateBy(player)
    end
    for _, victim in ipairs(victims) do
        table.insert(dying, victim)
    end
    return stolen
end

local function finishKillAndSteal(stolen)
    -- Animations run in simulation time.
    local deadline = core.getSimulationTime() + 30
    while #dying > 0 do
        if core.getSimulationTime() > deadline then
            error(string.format('%d victims have not finished dying after 30 s of simulation time', #dying))
        end
        coroutine.yield()
    end
    for _, item in ipairs(stolen) do
        if item:isValid() and item.count > 0 and item.cell ~= nil then
            item:remove()
        end
    end
    flush()
end

local function addActiveScripts(ids, player)
    local objects = {}
    for i = 1, ACTIVE_SCRIPTED do
        local object = world.createObject(ids.container[i % #ids.container + 1], 1)
        object:teleport(player.cell, nearPlayer(player, 1000 + i))
        objects[i] = object
    end
    flush()
    for i, object in ipairs(objects) do
        object:addScript('actor.lua', scriptState(i))
    end
    flush()
end

-- An active spell on the player would make the save fail to load: example-suite has no VFX_DefaultHit static.
local function setPlayerState(ids, journalEntries)
    local player = world.players[1]
    giveItems(player, ids.items, 0, 60)
    giveItems(player, ids.made, 0, #ids.made)
    local spells = types.Actor.spells(player)
    for _, id in ipairs(ids.spells) do
        spells:add(id)
    end
    player:sendEvent('SaveBenchmarkSelectSpell', ids.spells[1])
    for i = 0, TOPICS - 1 do
        types.Player.addTopic(player, 'save benchmark topic ' .. i)
        step(1)
    end
    local quests = types.Player.quests(player)
    local added = 0
    local quest = 0
    while added < journalEntries do
        local entries = math.min(QUEST_STAGES, journalEntries - added)
        for stage = 1, entries do
            quests['save_benchmark_quest_' .. quest]:addJournalEntry(stage * 10)
            step(1)
        end
        added = added + entries
        quest = quest + 1
    end
    flush()
end

-- Sums of the state the generator gives the objects. They have to be the same after loading the save.
local function aggregate(total)
    local result = {}
    local function add(key, value)
        result[key] = (result[key] or 0) + value
    end
    for _, coordinates in ipairs(getCells(cellCount(total))) do
        for _, object in ipairs(world.getExteriorCell(coordinates.x, coordinates.y):getAll()) do
            for _, entry in ipairs(TYPES) do
                if entry.type.objectIsInstance(object) then
                    add(entry.name, 1)
                    break
                end
            end
            if types.Actor.objectIsInstance(object) then
                add('actor items', #types.Actor.inventory(object):getAll())
                for _ in pairs(types.Actor.spells(object)) do
                    add('actor spells', 1)
                end
                if object:hasScript('actor.lua') then
                    add('actor scripts', 1)
                end
            elseif types.Container.objectIsInstance(object) then
                add('container items', #types.Container.inventory(object):getAll())
                if not types.Container.inventory(object):isResolved() then
                    add('unresolved containers', 1)
                end
            end
            if types.Lockable.objectIsInstance(object) and types.Lockable.isLocked(object) then
                add('locked', 1)
            end
            if object.owner.recordId ~= nil then
                add('owned', 1)
            end
            if object.scale ~= 1 then
                add('scaled', 1)
            end
            if not object.enabled then
                add('disabled', 1)
            end
        end
    end
    return result
end

local expected = {}

local function getJournalEntries(k)
    return math.floor(JOURNAL_PER_UNIT * k + 0.5)
end

local function generate(size)
    local start = core.getRealTime()
    local ids = getIds()
    local counts, total = getCounts(size.k)
    local sequence = makeSequence(counts, total)
    local cells = getCells(cellCount(total))
    local journalEntries = getJournalEntries(size.k)
    assert(cells[#cells].y <= MAP_MAX_Y, 'the generated cells leave the map bounds of the content file')
    assert(math.ceil(journalEntries / QUEST_STAGES) <= CONTENT_QUESTS, 'the content file has too few journal quests')
    local stolen = startKillAndSteal(ids, world.players[1])
    local objects = {}
    local used = {}
    for index, kind in ipairs(sequence) do
        local recordIds = ids[kind]
        used[kind] = (used[kind] or 0) + 1
        local object = world.createObject(recordIds[used[kind] % #recordIds + 1], 1)
        object:teleport('', position(cells, index - 1))
        objects[index] = object
        step(1)
    end
    flush()
    local seen = {}
    for index, kind in ipairs(sequence) do
        seen[kind] = (seen[kind] or 0) + 1
        setState(kind, objects[index], seen[kind], ids)
        step(1)
    end
    -- Lets the collector free both lists before the rest of the generation, which counts against the Lua memory limit.
    objects = nil -- luacheck: ignore 311
    sequence = nil -- luacheck: ignore 311
    flush()
    setPlayerState(ids, journalEntries)
    addActiveScripts(ids, world.players[1])
    finishKillAndSteal(stolen)
    expected[size.name] = aggregate(total)
    print(
        string.format(
            'SAVE_BENCHMARK generate size=%s k=%.2f objects=%d cells=%d journal=%d ms=%.1f',
            size.name,
            size.k,
            total,
            cellCount(total),
            journalEntries,
            (core.getRealTime() - start) * 1000
        )
    )
end

-- Moves one enabled object that is not an actor in each changed cell up by a unit: positions are not among the verified
-- sums, and teleporting enables a disabled object.
local function changeCells(size)
    local _, total = getCounts(size.k)
    local cells = getCells(cellCount(total))
    local count = math.max(1, math.floor(#cells * CHANGED_CELL_SHARE + 0.5))
    for i = 0, count - 1 do
        local coordinates = cells[(changeRound * count + i) % #cells + 1]
        for _, object in ipairs(world.getExteriorCell(coordinates.x, coordinates.y):getAll()) do
            if object.enabled and not types.Actor.objectIsInstance(object) then
                object:teleport(object.cell, object.position + util.vector3(0, 0, 1))
                break
            end
        end
    end
    changeRound = changeRound + 1
end

local function verify(size)
    local counts, total = getCounts(size.k)
    local kinds = {}
    for _, entry in ipairs(counts) do
        kinds[entry.kind] = entry.count
    end
    kinds.container = kinds.containerSmall + kinds.containerItems
    local actual = aggregate(total)
    for _, entry in ipairs(TYPES) do
        testing.expectEqual(actual[entry.name] or 0, kinds[entry.name], entry.name .. ' count')
    end
    testing.expectEqual(actual['unresolved containers'] or 0, 0, 'unresolved containers')
    local before = expected[size.name]
    testing.expect(before ~= nil, 'no state recorded before saving')
    -- Equal sums before and after are worthless if the generator gave no state at all.
    -- Active spells added to an inactive actor are saved but not listed until the actor is updated, so they are not
    -- among the sums.
    local keys = {
        'actor items',
        'actor spells',
        'actor scripts',
        'container items',
        'locked',
        'owned',
        'scaled',
        'disabled',
    }
    for _, key in ipairs(keys) do
        testing.expectGreaterThan(before[key] or 0, 0, key .. ' before saving')
    end
    for key, value in pairs(before) do
        testing.expectEqual(actual[key] or 0, value, key)
    end
    for key, value in pairs(actual) do
        testing.expectEqual(value, before[key] or 0, key)
    end
    local player = world.players[1]
    testing.expectEqual(
        #types.Player.journal(player).journalTextEntries,
        getJournalEntries(size.k),
        'journal entries'
    )
    local sums = {}
    for key, value in pairs(actual) do
        table.insert(sums, string.format('%s=%d', key:gsub(' ', '_'), value))
    end
    table.sort(sums)
    print(string.format('SAVE_BENCHMARK verify size=%s objects=%d %s', size.name, total, table.concat(sums, ' ')))
end

for _, size in ipairs(SIZES) do
    testing.registerGlobalTestStep('generate ' .. size.name, function()
        generate(size)
    end)
    testing.registerGlobalTestStep('verify ' .. size.name, function()
        verify(size)
    end)
    testing.registerGlobalTestStep('change ' .. size.name, function()
        changeCells(size)
    end)
end

return {
    engineHandlers = {
        onUpdate = function(dt)
            removeDeadVictims()
            testing.updateGlobal(dt)
        end,
        onSave = function()
            print(string.format('SAVE_BENCHMARK phase=global t=%.6f', core.getRealTime()))
            return { expected = expected }
        end,
        onLoad = function(data)
            expected = data and data.expected or {}
        end,
    },
    eventHandlers = testing.globalEventHandlers,
}
