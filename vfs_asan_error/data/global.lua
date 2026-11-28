local vfs = require('openmw.vfs')
local world = require('openmw.world')
local types = require('openmw.types')

local started = false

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
            while not started do
                coroutine.yield()
            end
            vfs.open('test_vfs_dir/test.txt'):lines()
            types.Player.sendMenuEvent(world.players[1], 'finished')
        end),
    },
    eventHandlers = {
        run = function()
            started = true
        end
    },
}
