local types = require('openmw.types')
local world = require('openmw.world')
local common = require('lua_api_probe.common')

local runner = nil

local function finish(data)
    types.Player.sendMenuEvent(world.players[1], 'probeCellFinished', data)
end

return {
    engineHandlers = {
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
                common.runCell(cell, { context = 'global', player = world.players[1] })
                finish(data)
            end)
        end,
        probeCellFinished = finish,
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
