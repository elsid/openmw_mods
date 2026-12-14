local core = require('openmw.core')
local postprocessing = require('openmw.postprocessing')
local util = require('openmw.util')

local shaderName = 'lua_uniform_array_memory'
local arraySize = 176
local secondsIdle = 15
local secondsSetting = 10
local callsPerFrame = 50

local shader
local calls = 0
local start
local step = 'start'
local values = {}

for i = 1, arraySize do
    values[i] = util.vector4(i, 0, 0, 1)
end

return {
    engineHandlers = {
        onFrame = function()
            local now = core.getRealTime()
            if step == 'start' then
                shader = postprocessing.load(shaderName)
                shader:enable()
                start = now
                step = 'idle'
                print(string.format('CHECK: shader %s enabled, %d s without setting the uniform', shaderName,
                    secondsIdle))
            elseif step == 'idle' and now - start > secondsIdle then
                start = now
                step = 'setting'
                print(string.format('CHECK: setting %d vec4 of the array uniform %d times a frame for %d s', arraySize,
                    callsPerFrame, secondsSetting))
            elseif step == 'setting' then
                for _ = 1, callsPerFrame do
                    calls = calls + 1
                    values[1] = util.vector4(calls, 0, 0, 1)
                    shader:setVector4Array('uValues', values)
                end
                if now - start > secondsSetting then
                    step = 'done'
                    print(string.format('CHECK: done setting the array uniform, %d calls', calls))
                end
            end
        end,
    },
}
