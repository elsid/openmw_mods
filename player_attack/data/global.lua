local world = require('openmw.world')

local function makeCoroutine(fn)
    local co = coroutine.create(fn)
    return function()
        if coroutine.status(co) ~= 'dead' then
            coroutine.resume(co)
        end
    end
end

return {
    engineHandlers = {
        onUpdate = makeCoroutine(function()
            world.createObject('basic_dagger1h', 1):moveInto(world.players[1])
        end),
    },
}
