local core = require('openmw.core')
local self = require('openmw.self')
local types = require('openmw.types')

local frame = 0
local expected

return {
    engineHandlers = {
        onUpdate = function()
            frame = frame + 1
            local strength = types.Actor.stats.attributes.strength(self)
            if frame == 1 then
                local ok = pcall(function() types.Actor.stats.dynamic.health(self).current = 'x' end)
                print(string.format('CHECK: health.current = "x" returned %s', ok))
            elseif frame == 10 then
                expected = strength.base + 1
                print(string.format('CHECK: strength.base = %s', expected))
                strength.base = expected
            elseif frame == 20 then
                core.sendGlobalEvent('StatWriteWrongTypeCheck', { player = self.object, expected = expected })
            end
        end,
    },
}
