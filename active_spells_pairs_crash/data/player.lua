local self = require('openmw.self')
local types = require('openmw.types')

return {
    engineHandlers = {
        onInit = function()
            local iterator = coroutine.wrap(function() return (pairs(types.Actor.activeSpells(self))) end)()
            -- Garbage enough for a collection that frees the coroutine while the iterator is still referenced.
            for _ = 1, 300000 do
                local _ = { 1 }
            end
            print('CHECK: the active spells iterator outlived its coroutine', pcall(iterator))
        end,
    },
}
