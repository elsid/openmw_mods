local types = require('openmw.types')

return {
    eventHandlers = {
        StatWriteWrongTypeCheck = function(data)
            local strength = types.Actor.stats.attributes.strength(data.player).base
            if strength == data.expected then
                print(string.format('OK: the write after a write of a wrong type took effect: strength %s', strength))
            else
                print(string.format('FAIL: the write after a write of a wrong type is lost: strength %s, expected %s',
                    strength, data.expected))
            end
            types.Player.sendMenuEvent(data.player, 'StatWriteWrongTypeDone')
        end,
    },
}
