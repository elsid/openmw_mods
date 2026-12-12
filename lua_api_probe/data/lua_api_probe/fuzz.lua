-- Calls a package function with each class of wrong value its parameters could get:
-- the same value as the first, the first two and the first three arguments. An error is the expected result; a crash
-- or a hang is what the runner records. Run from a cell: return require('lua_api_probe.fuzz').run(probe, path)
local util = require('openmw.util')

local M = {}

local function deepTable(depth)
    local root = {}
    local node = root
    for _ = 1, depth do
        node.child = {}
        node[1] = node.child
        node = node.child
    end
    return root
end

local function values()
    local cyclic = {}
    cyclic.self = cyclic
    cyclic[1] = cyclic
    local throwing = setmetatable({}, {
        __index = function()
            error('probe __index')
        end,
        __len = function()
            error('probe __len')
        end,
    })
    return {
        { 'nil', nil },
        { 'nan', 0 / 0 },
        { 'inf', 1 / 0 },
        { '-inf', -1 / 0 },
        { '-1', -1 },
        { '0', 0 },
        { '0.5', 0.5 },
        { '2^31', 2 ^ 31 },
        { '-2^31-1', -2 ^ 31 - 1 },
        { '2^53', 2 ^ 53 },
        { '1e308', 1e308 },
        { 'empty string', '' },
        { 'long string', string.rep('x', 65536) },
        { 'zero byte', 'a\0b' },
        { 'Player', 'Player' },
        { 'empty table', {} },
        { 'nested table', { {}, { {} }, a = {} } },
        { 'deep table', deepTable(300) },
        { 'cyclic table', cyclic },
        { 'throwing table', throwing },
        { 'vector3', util.vector3(1, 2, 3) },
        { 'nan vector2', util.vector2(0 / 0, 0 / 0) },
        { 'color', util.color.rgb(1, 1, 1) },
        { 'function', function() end },
        { 'coroutine', coroutine.create(function() end) },
        { 'true', true },
    }
end

local packages = {
    'openmw.ambient', 'openmw.animation', 'openmw.async', 'openmw.camera', 'openmw.content', 'openmw.core',
    'openmw.debug', 'openmw.input', 'openmw.interfaces', 'openmw.markup', 'openmw.menu', 'openmw.nearby',
    'openmw.postprocessing', 'openmw.self', 'openmw.storage', 'openmw.types', 'openmw.ui', 'openmw.util',
    'openmw.vfs', 'openmw.world', 'openmw_aux.calendar', 'openmw_aux.time', 'openmw_aux.ui', 'openmw_aux.util',
}

local function resolve(path)
    for _, name in ipairs(packages) do
        if path == name or path:sub(1, #name + 1) == name .. '.' then
            local value = require(name)
            for key in path:sub(#name + 2):gmatch('[^.]+') do
                value = value[key]
            end
            return value
        end
    end
    error('no package for ' .. path)
end

function M.run(probe, path)
    local f = resolve(path)
    if type(f) ~= 'function' then
        error(path .. ' is ' .. type(f))
    end
    local returned, failed = 0, 0
    for _, entry in ipairs(values()) do
        local value = entry[2]
        for arity = 1, 3 do
            local ok
            if arity == 1 then
                ok = pcall(f, value)
            elseif arity == 2 then
                ok = pcall(f, value, value)
            else
                ok = pcall(f, value, value, value)
            end
            if ok then
                returned = returned + 1
            else
                failed = failed + 1
            end
        end
        if probe.frames ~= nil then
            probe.frames(1)
        end
    end
    return returned, failed
end

return M
