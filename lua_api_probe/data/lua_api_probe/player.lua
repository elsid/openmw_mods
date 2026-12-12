local core = require('openmw.core')
local self = require('openmw.self')
local types = require('openmw.types')
local changes = require('lua_api_probe.changes')
local common = require('lua_api_probe.common')
local snapshot = require('lua_api_probe.snapshot')

local runner = nil

-- Functions changes.player may set to run in engine handlers of this script.
local hooks = {}

-- Helpers a menu cell calls with probe.global('player.<name>', data), through the global script.
local helpers = {
    snapshot = function()
        return snapshot.player(self)
    end,
    change = function(name)
        local change = changes.player[name]
        if change == nil then
            error('unknown player change ' .. tostring(name))
        end
        return change(self, hooks)
    end,
}

local function frames(count)
    for _ = 1, count do
        coroutine.yield()
    end
end

return {
    engineHandlers = {
        onTeleported = function()
            if hooks.onTeleported ~= nil then
                hooks.onTeleported()
            end
        end,
        onFrame = function()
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
            runner = coroutine.create(function()
                common.runCell(cell, { context = 'player', player = self, frames = frames })
                core.sendGlobalEvent('probeCellFinished', data)
            end)
        end,
        probePlayerHelper = function(data)
            local helper = helpers[data.name:sub(8)]
            local ok, value = false, 'unknown player helper ' .. tostring(data.name)
            if helper ~= nil then
                ok, value = pcall(helper, data.data)
            end
            local result = { token = data.token }
            if ok then
                result.value = value
            else
                result.error = common.oneLine(value)
            end
            core.sendGlobalEvent('probePlayerHelperDone', result)
        end,
        probeKillPlayer = function()
            types.Actor.stats.dynamic.health(self).current = 0
        end,
        probeDumpSurface = function()
            common.dumpSurface('player')
            core.sendGlobalEvent('probeSurfaceDone')
        end,
    },
}
