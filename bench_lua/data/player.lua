local util = require("openmw.util")
local core = require("openmw.core")

-- pure-lua math

local this = {}

function this.remap(value, lowIn, highIn, lowOut, highOut)
    return lowOut + (value - lowIn) * (highOut - lowOut) / (highIn - lowIn)
end

-- benchmarks

local function cppRemap()
    return util.remap(math.random(), 0, 1, 0, 100)
end

local function luaRemap()
    return this.remap(math.random(), 0, 1, 0, 100)
end

local function luaRandom()
    return math.random()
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

local function luaGoldenSectionSearch()
    local a = math.random()
    local function polynomial(x)
        return (((x - 14) * x + 60) * x - 70) * x + a
    end
    return goldenSectionSearch(0, 2, 1000, polynomial)
end

local function timeit(f, n)
    local s = core.getRealTime()
    local result = 0
    for _ = 1, n or 1 do
        result = result + f()
    end
    local e = core.getRealTime()
    return e - s, result
end

local frame = 0

local function onUpdate()
    frame = frame + 1
    if frame < 50 or 60 <= frame then
        return
    end
    local omwRemapDuration, omwRemapResult = timeit(cppRemap, 1000000)
    local luaRemapDuration, luaRemapResult = timeit(luaRemap, 1000000)
    local luaRandomDuration, luaRandomResult = timeit(luaRandom, 1000000)
    local luaGoldenSectionSearchDuration, luaGoldenSectionSearchResult = timeit(luaGoldenSectionSearch, 1000)
    print(string.format("cppRemap %.8f %f", omwRemapDuration, omwRemapResult))
    print(string.format("luaRemap %.8f %f", luaRemapDuration, luaRemapResult))
    print(string.format("luaRandom %.8f %f", luaRandomDuration, luaRandomResult))
    print(string.format("luaGoldenSectionSearch %.8f %f", luaGoldenSectionSearchDuration, luaGoldenSectionSearchResult))
end

return {
    engineHandlers = {
        onUpdate = onUpdate,
    }
}
