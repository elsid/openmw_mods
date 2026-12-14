local types = require('openmw.types')
local world = require('openmw.world')

-- From about 2^31 the float animation time can no longer move by one loop; 1e7 hangs only with some content.
local scale = 2 ^ 31

return {
    engineHandlers = {
        onNewGame = function()
            print(string.format('CHECK: world.setSimulationTimeScale(%g)', scale))
            world.setSimulationTimeScale(scale)
            types.Player.sendMenuEvent(world.players[1], 'SimulationTimeScaleHangSet')
        end,
    },
}
