local core = require('openmw.core')
local testing = require('testing_util')
local util = require('openmw.util')

-- Lua micro-benchmarks: every test times its calls with the real time clock, prints the duration and checks the result,
-- so a broken benchmark fails instead of printing a meaningless time.

local CALLS = 1000000
local SEARCHES = 1000

local function luaRemap(value, lowIn, highIn, lowOut, highOut)
    return lowOut + (value - lowIn) * (highOut - lowOut) / (highIn - lowIn)
end

local function goldenSectionSearch(a, b, iterations, f)
    local x1 = 0
    local y1 = 0
    local x2 = 0
    local y2 = 0
    local is1 = false
    local is2 = false
    local invertedPhi = 2 / (1 + math.sqrt(5))
    for _ = 1, iterations do
        if not is1 then
            x1 = b - (b - a) * invertedPhi
            y1 = f(x1)
            is1 = true
        end
        if not is2 then
            x2 = a + (b - a) * invertedPhi
            y2 = f(x2)
            is2 = true
        end
        if y1 < y2 then
            b = x2
            x2 = x1
            y2 = y1
            is1 = false
        else
            a = x1
            x1 = x2
            y1 = y2
            is2 = false
        end
    end
    return (a + b) / 2
end

-- Calls f n times, prints the duration and returns the sum of the results.
local function timeit(name, f, n)
    local start = core.getRealTime()
    local result = 0
    for _ = 1, n do
        result = result + f()
    end
    print(string.format('bench_lua %s calls=%d seconds=%.8f', name, n, core.getRealTime() - start))
    return result
end

testing.registerLocalTest('util.remap called from Lua should map into the output range', function()
    local sum = timeit('cppRemap', function() return util.remap(math.random(), 0, 1, 0, 100) end, CALLS)
    testing.expectEqualWithDelta(sum / CALLS, 50, 1)
end)

testing.registerLocalTest('remap written in Lua should map into the output range', function()
    local sum = timeit('luaRemap', function() return luaRemap(math.random(), 0, 1, 0, 100) end, CALLS)
    testing.expectEqualWithDelta(sum / CALLS, 50, 1)
end)

testing.registerLocalTest('math.random should return values in the unit interval', function()
    local sum = timeit('luaRandom', math.random, CALLS)
    testing.expectEqualWithDelta(sum / CALLS, 0.5, 0.01)
end)

testing.registerLocalTest('golden section search in Lua should find the minimum of a quartic', function()
    -- (((x - 14) x + 60) x - 70) x + a has its minimum on [0, 2] at x = 0.78088 for every a.
    local sum = timeit('luaGoldenSectionSearch', function()
        local a = math.random()
        return goldenSectionSearch(0, 2, 1000, function(x) return (((x - 14) * x + 60) * x - 70) * x + a end)
    end, SEARCHES)
    testing.expectEqualWithDelta(sum / SEARCHES, 0.78088, 1e-4)
end)

return {
    engineHandlers = {
        onFrame = testing.updateLocal,
    },
    eventHandlers = testing.localEventHandlers,
}
