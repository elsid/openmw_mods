-- Random calls of the functions a context can reach: a seed picks a function of the
-- packages and arguments from pools of values of every kind, objects removed or not, records, vectors, numbers with
-- NaN and strings. Each call is printed before it is made, so the last PROBE_CALL line in the output of a crashed
-- openmw names the call. Run from a cell: return require('lua_api_probe.random').run(probe, seed, calls)
local util = require('openmw.util')

local M = {}

local denied = {
    ['openmw.core.quit'] = true,
    ['openmw.menu.quit'] = true,
    ['openmw.menu.newGame'] = true,
    ['openmw.menu.loadGame'] = true,
    ['openmw.debug.reloadLua'] = true,
    ['openmw.world.pause'] = true,
    ['openmw.world.advanceTime'] = true,
    ['openmw.world.setSimulationTimeScale'] = true,
    ['openmw.debug.takeScreenshot'] = true,
}

local packages = {
    'openmw.ambient', 'openmw.animation', 'openmw.async', 'openmw.camera', 'openmw.core', 'openmw.debug',
    'openmw.input', 'openmw.markup', 'openmw.menu', 'openmw.nearby', 'openmw.postprocessing', 'openmw.self',
    'openmw.storage', 'openmw.types', 'openmw.ui', 'openmw.util', 'openmw.vfs', 'openmw.world',
}

local function collect(path, value, depth, out, visited)
    local kind = type(value)
    if kind == 'function' then
        if not denied[path] then
            table.insert(out, { path, value })
        end
        return
    end
    if depth > 4 or (kind ~= 'table' and kind ~= 'userdata') or visited[value] then
        return
    end
    visited[value] = true
    local keys = {}
    pcall(function()
        for key in pairs(value) do
            if type(key) == 'string' then
                table.insert(keys, key)
            end
        end
    end)
    table.sort(keys)
    for _, key in ipairs(keys) do
        local ok, child = pcall(function() return value[key] end)
        if ok then
            collect(path .. '.' .. key, child, depth + 1, out, visited)
        end
    end
end

local function functions()
    local out = {}
    for _, name in ipairs(packages) do
        local ok, package = pcall(require, name)
        if ok then
            collect(name, package, 0, out, {})
        end
    end
    return out
end

local function pool(probe)
    local values = { nil, 0, 1, -1, 0.5, 0 / 0, 1 / 0, 1e9, '', 'x', 'Player', 'basic_dagger1h', 'Journal',
        'fortifyhealth', util.vector3(0, 0, 0), util.vector3(1e9, 0, 0), util.vector2(1, 1), util.color.rgb(1, 0, 0),
        util.transform.identity, {}, { 1, 2 }, { a = 1 }, true, false, function() end }
    local function add(f)
        local ok, value = pcall(f)
        if ok and value ~= nil then
            table.insert(values, value)
        end
    end
    add(function() return probe.player end)
    add(function() return probe.player.cell end)
    add(function() return require('openmw.core').magic.spells.records[1] end)
    add(function() return require('openmw.core').magic.effects.records.fortifyhealth end)
    add(function() return require('openmw.core').weather.records[1] end)
    add(function() return require('openmw.async'):callback(function() end) end)
    add(function() return require('openmw.storage').playerSection('ProbeRandom') end)
    add(function()
        local world = require('openmw.world')
        local o = world.createObject('basic_dagger1h')
        o:teleport(probe.player.cell, probe.player.position + util.vector3(0, 80, 0))
        return o
    end)
    add(function()
        local world = require('openmw.world')
        local o = world.createObject('basic_dagger1h')
        o:teleport(probe.player.cell, probe.player.position)
        o:remove()
        return o
    end)
    add(function() return require('openmw.nearby').items[1] end)
    add(function() return require('openmw.nearby').actors[1] end)
    add(function() return require('openmw.types').Actor.inventory(probe.player) end)
    return values
end

local function makeRandom(seed)
    local state = seed % 2147483647
    if state <= 0 then
        state = state + 2147483646
    end
    return function(n)
        state = state * 16807 % 2147483647
        return state % n + 1
    end
end

function M.run(probe, seed, calls)
    local random = makeRandom(seed)
    local list = functions()
    local values = pool(probe)
    local failed = 0
    for i = 1, calls do
        local entry = list[random(#list)]
        local args = {}
        local count = random(4) - 1
        for j = 1, count do
            args[j] = values[random(#values + 1)]
        end
        print('PROBE_CALL', seed, i, entry[1], count)
        local ok = pcall(entry[2], args[1], args[2], args[3])
        if not ok then
            failed = failed + 1
        end
        if i % 10 == 0 and probe.frames ~= nil then
            probe.frames(1)
        end
    end
    return #list, failed
end

return M
