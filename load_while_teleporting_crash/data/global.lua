local core = require('openmw.core')
local types = require('openmw.types')
local util = require('openmw.util')
local world = require('openmw.world')
local common = require('common')

local teleport = false

return {
    engineHandlers = {
        onUpdate = common.makeCoroutineWithErrorReporting(function()
            while not teleport do
                coroutine.yield()
            end

            print(string.format('[%s] initializing landracer', core.getSimulationTime()))
            local player = world.players[1]
            local landracer = world.createObject('landracer')
            landracer:teleport(player.cell, player.position + util.vector3(0, 500, 0))
            coroutine.yield()

            print(string.format('[%s] activating door', core.getSimulationTime()))
            local door = world.getObjectByFormId(core.getFormId('the_hub.omwaddon', 26))
            door:activateBy(player)
            coroutine.yield()

            print(string.format('[%s] teleporting landracer', core.getSimulationTime()))
            landracer:teleport(player.cell, player.position)
            coroutine.yield()

            types.Player.sendMenuEvent(player, 'teleported')
        end),
    },
    eventHandlers = {
        initPlayer = function()
            local player = world.players[1]
            player:teleport('Museum of Wonders', util.vector3(0, -1500, 111), util.transform.rotateZ(math.rad(180)))
            print(string.format('[%s] player is initialized', core.getSimulationTime()))
        end,
        teleport = function()
            teleport = true
        end,
    },
}
