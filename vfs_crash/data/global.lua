local vfs = require('openmw.vfs')

local lines
local state = 'created'

local function openFile()
    -- lines = vfs.open('global.lua'):lines()
    lines = vfs.lines('global.lua')
    state = 'opened'
end

local co = coroutine.create(openFile)

return {
    engineHandlers = {
        onUpdate = function()
            if state == 'created' then
                coroutine.resume(co)
            elseif state == 'opened' then
                co = nil
                state = 'collected'
            elseif state == 'collected' then
                local line = lines()
                if line ~= nil then
                    print(line)
                else
                    state = 'done'
                end
            end
        end,
    },
}
