local core = require('openmw.core')
local self = require('openmw.self')
local types = require('openmw.types')
local common = require('lua_api_probe.common')

local runner = nil

return {
    engineHandlers = {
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
                common.runCell(cell, { context = 'player', player = self })
                core.sendGlobalEvent('probeCellFinished', data)
            end)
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
