local M = {}

local function loadConfig()
    local ok, config = pcall(require, 'probe_config')
    if not ok then
        print('PROBE_ERROR', 'no probe_config module: ' .. tostring(config))
        return { mode = 'none', cells = {} }
    end
    return config
end

M.config = loadConfig()

local maxValueLength = 200

local function oneLine(text)
    text = tostring(text):gsub('[\t\r\n]+', ' ')
    if #text > maxValueLength then
        text = text:sub(1, maxValueLength) .. '...'
    end
    return text
end

local function formatValues(count, values)
    local parts = {}
    for i = 1, count do
        local value = values[i]
        local ok, text = pcall(tostring, value)
        if not ok then
            text = '<' .. type(value) .. ', tostring failed: ' .. tostring(text) .. '>'
        end
        parts[i] = text
    end
    return oneLine(table.concat(parts, ', '))
end

local function packResults(ok, ...)
    return ok, select('#', ...), { ... }
end

-- Runs cell.run(helpers) and prints one PROBE_RESULT line: returned with the values, or error with the message.
-- helpers.note(text) prints a PROBE_NOTE line of any length for the cell.
-- The cell may yield: it runs inside the coroutine of its context.
function M.runCell(cell, helpers)
    helpers.note = function(text)
        print('PROBE_NOTE', cell.id, (tostring(text):gsub('[\t\r\n]+', ' ')))
    end
    local ok, count, values = packResults(pcall(cell.run, helpers))
    if ok then
        print('PROBE_RESULT', cell.id, 'returned', formatValues(count, values))
    else
        print('PROBE_RESULT', cell.id, 'error', oneLine(values[1]))
    end
end

M.oneLine = oneLine

-- The first of the ids the content has, else the first record: the example-suite ids first, then Morrowind ones.
local function recordId(recordType, ids)
    local records = require('openmw.types')[recordType].records
    for _, id in ipairs(ids) do
        if records[id] ~= nil then
            return id
        end
    end
    return records[1].id
end

function M.weaponId()
    return recordId('Weapon', { 'basic_dagger1h', 'iron dagger' })
end

function M.containerId()
    return recordId('Container', { 'Hub_Chest01', 'chest_small_01' })
end

M.packages = {
    'openmw.ambient',
    'openmw.animation',
    'openmw.async',
    'openmw.camera',
    'openmw.content',
    'openmw.core',
    'openmw.debug',
    'openmw.input',
    'openmw.interfaces',
    'openmw.markup',
    'openmw.menu',
    'openmw.nearby',
    'openmw.postprocessing',
    'openmw.self',
    'openmw.storage',
    'openmw.types',
    'openmw.ui',
    'openmw.util',
    'openmw.vfs',
    'openmw.world',
    'openmw_aux.calendar',
    'openmw_aux.time',
    'openmw_aux.ui',
    'openmw_aux.util',
}

local maxDepth = 6

local function canIterate(value)
    local kind = type(value)
    if kind ~= 'table' and kind ~= 'userdata' then
        return false
    end
    return pcall(pairs, value)
end

local function sortedKeys(value)
    local keys = {}
    local ok = pcall(function()
        for key in pairs(value) do
            if type(key) == 'string' then
                table.insert(keys, key)
            end
        end
    end)
    table.sort(keys)
    return keys, ok
end

local function walk(path, value, depth, visited, emit)
    local ok, kind = pcall(type, value)
    emit(path, ok and kind or 'unknown')
    if depth >= maxDepth or not canIterate(value) or visited[value] then
        return
    end
    visited[value] = true
    local keys, iterated = sortedKeys(value)
    if not iterated then
        emit(path .. '.<pairs failed>', 'error')
    end
    for _, key in ipairs(keys) do
        local readOk, child = pcall(function() return value[key] end)
        if readOk then
            walk(path .. '.' .. key, child, depth + 1, visited, emit)
        else
            emit(path .. '.' .. key, 'error: ' .. oneLine(child))
        end
    end
end

-- Prints a SURFACE line per name reachable from each package that this context can require: path and type. Methods
-- of userdata types (objects, records) can't be iterated and are not listed.
function M.dumpSurface(context)
    for _, name in ipairs(M.packages) do
        local ok, package = pcall(require, name)
        if ok then
            walk(name, package, 0, {}, function(path, kind)
                print('SURFACE', context, path, kind)
            end)
        end
    end
    print('SURFACE_DONE', context)
end

return M
