local world = require('openmw.world')

return {
    eventHandlers = {
        DeathQuestionFlagKillPlayer = function()
            world.players[1]:sendEvent('DeathQuestionFlagKillPlayer')
        end,
    },
}
