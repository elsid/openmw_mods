-- What a script context can read about the session, as strings keyed by name, for comparing two sessions.
-- Getters that change every frame are skipped.
local M = {}

local volatile = {
    getCursorPosition = true,
    getFocusRay = true,
    getGameTime = true,
    getMouseMoveX = true,
    getMouseMoveY = true,
    getPitch = true,
    getPosition = true,
    getRealFrameDuration = true,
    getRealTime = true,
    getRoll = true,
    getSimulationTime = true,
    getTrackedPosition = true,
    getViewTransform = true,
    getYaw = true,
    getCurrentSunLightDirection = true,
    getCurrentSunPercentage = true,
    getCurrentSunVisibility = true,
    getCurrentWindSpeed = true,
    getCurrentStormDirection = true,
    getTransition = true,
}

-- Global mwscript variables that change with time.
local volatileVariables = { gamehour = true, random100 = true }

local function format(value)
    if type(value) == 'table' then
        local parts = {}
        for k, v in pairs(value) do
            table.insert(parts, tostring(k) .. '=' .. format(v))
        end
        table.sort(parts)
        return '{' .. table.concat(parts, ',') .. '}'
    end
    local ok, text = pcall(tostring, value)
    if not ok then
        return '<tostring failed>'
    end
    return (text:gsub('0x%x+', '0x'))
end

local function put(values, key, ok, ...)
    if not ok then
        values[key] = 'error: ' .. tostring((...)):gsub('0x%x+', '0x')
        return
    end
    local parts = {}
    for i = 1, select('#', ...) do
        parts[i] = format((select(i, ...)))
    end
    values[key] = table.concat(parts, ', ')
end

local function sortedFunctions(package)
    local names = {}
    for name, value in pairs(package) do
        if type(name) == 'string' and type(value) == 'function' then
            table.insert(names, name)
        end
    end
    table.sort(names)
    return names
end

local function getters(values, prefix, package, ...)
    if package == nil then
        return
    end
    for _, name in ipairs(sortedFunctions(package)) do
        if (name:match('^_?get') or name:match('^_?is')) and not volatile[name] then
            put(values, prefix .. name, pcall(package[name], ...))
        end
    end
end

local function controlSwitches(values, prefix, get, switches, subject)
    if switches == nil then
        return
    end
    for name, switch in pairs(switches) do
        if subject ~= nil then
            put(values, prefix .. 'getControlSwitch.' .. name, pcall(get, subject, switch))
        else
            put(values, prefix .. 'getControlSwitch.' .. name, pcall(get, switch))
        end
    end
end

local function optional(name)
    local ok, package = pcall(require, name)
    return ok and package or nil
end

local weatherFields = {
    'name', 'windSpeed', 'cloudSpeed', 'cloudTexture', 'cloudsMaximumPercent', 'glareView', 'isStorm',
    'rainSpeed', 'thunderFrequency', 'thunderThreshold', 'ambientLoopSoundID', 'rainLoopSoundID',
    'transitionDelta', 'skyColor', 'fogColor', 'ambientColor', 'sunColor', 'sunDiscSunsetColor',
}

function M.menu()
    local values = {}
    local core = require('openmw.core')
    local ui = require('openmw.ui')
    local input = require('openmw.input')
    local storage = require('openmw.storage')
    put(values, 'menu.state', true, require('openmw.menu').getState())
    getters(values, 'menu.core.', core)
    getters(values, 'menu.ui.', ui)
    getters(values, 'menu.input.', input)
    controlSwitches(values, 'menu.input.', input.getControlSwitch, input.CONTROL_SWITCH)
    local ok, windows = pcall(ui._getAllWindowIds)
    if ok then
        for _, id in pairs(windows) do
            put(values, 'menu.ui._isWindowVisible.' .. tostring(id), pcall(ui._isWindowVisible, id))
        end
    end
    put(values, 'menu.storage.allPlayerSections', pcall(function()
        local names = {}
        for name in pairs(storage.allPlayerSections()) do
            table.insert(names, name)
        end
        table.sort(names)
        return table.concat(names, ' ')
    end))
    return values
end

function M.global(player)
    local values = {}
    local core = require('openmw.core')
    local world = require('openmw.world')
    local types = require('openmw.types')
    getters(values, 'global.core.', core)
    getters(values, 'global.world.', world)
    put(values, 'global.world.getPausedTags', pcall(world.getPausedTags))
    getters(values, 'global.types.Player.', types.Player, player)
    getters(values, 'global.types.Actor.', types.Actor, player)
    getters(values, 'global.types.NPC.', types.NPC, player)
    controlSwitches(values, 'global.types.Player.', types.Player.getControlSwitch, types.Player.CONTROL_SWITCH, player)
    getters(values, 'global.core.weather.', core.weather, player.cell)
    for i, record in ipairs(core.weather.records) do
        for _, field in ipairs(weatherFields) do
            put(values, string.format('global.core.weather.records[%d].%s', i, field), pcall(function()
                return record[field]
            end))
        end
    end
    put(values, 'global.world.mwscript.getGlobalVariables', pcall(function()
        local parts = {}
        for name, value in pairs(world.mwscript.getGlobalVariables(player)) do
            if not volatileVariables[name] then
                table.insert(parts, tostring(name) .. '=' .. tostring(value))
            end
        end
        table.sort(parts)
        return table.concat(parts, ' ')
    end))
    return values
end

function M.player(self)
    local values = {}
    local ui = require('openmw.ui')
    local input = require('openmw.input')
    getters(values, 'player.camera.', optional('openmw.camera'))
    getters(values, 'player.debug.', optional('openmw.debug'))
    getters(values, 'player.ui.', ui)
    getters(values, 'player.input.', input)
    controlSwitches(values, 'player.input.', input.getControlSwitch, input.CONTROL_SWITCH)
    put(values, 'player.postprocessing.getChain', pcall(function()
        local names = {}
        for _, shader in ipairs(require('openmw.postprocessing').getChain()) do
            table.insert(names, tostring(shader))
        end
        return table.concat(names, ' ')
    end))
    local animation = optional('openmw.animation')
    if animation ~= nil then
        for _, group in ipairs({ 'idle', 'idle2', 'walkforward', 'runforward', 'idlespell', 'idlehh' }) do
            put(values, 'player.animation.isPlaying.' .. group, pcall(animation.isPlaying, self, group))
        end
        for name, boneGroup in pairs(animation.BONE_GROUP or {}) do
            put(values, 'player.animation.getActiveGroup.' .. name, pcall(animation.getActiveGroup, self, boneGroup))
        end
    end
    put(values, 'player.self.controls', pcall(function()
        local parts = {}
        local names = { 'movement', 'sideMovement', 'yawChange', 'pitchChange', 'run', 'sneak', 'jump', 'use' }
        for _, name in ipairs(names) do
            table.insert(parts, name .. '=' .. tostring(self.controls[name]))
        end
        return table.concat(parts, ' ')
    end))
    return values
end

-- Prints a note per key whose value differs and returns the number of such keys and their names.
function M.diff(before, after, note)
    local keys = {}
    local seen = {}
    for _, values in ipairs({ before, after }) do
        for key in pairs(values) do
            if not seen[key] then
                seen[key] = true
                table.insert(keys, key)
            end
        end
    end
    table.sort(keys)
    local differing = {}
    for _, key in ipairs(keys) do
        if before[key] ~= after[key] then
            table.insert(differing, key)
            note(string.format('%s: %s -> %s', key, tostring(before[key]), tostring(after[key])))
        end
    end
    return #differing, table.concat(differing, ' ')
end

return M
