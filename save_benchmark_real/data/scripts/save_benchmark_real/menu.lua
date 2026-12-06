local core = require('openmw.core')
local menu = require('openmw.menu')
local config = require('scripts.save_benchmark_real.config')

local function waitFrames(count)
    for _ = 1, count do
        coroutine.yield()
    end
end

local function waitSeconds(seconds)
    local deadline = core.getRealTime() + seconds
    while core.getRealTime() < deadline do
        coroutine.yield()
    end
end

local function timedSave(index, description, slot)
    local start = core.getRealTime()
    menu.saveGame(description, slot)
    local finish = core.getRealTime()
    print(string.format('SAVE_BENCHMARK save size=%s index=%d start=%.6f end=%.6f', config.size, index, start, finish))
end

local function run()
    waitFrames(1)
    menu.loadGame(config.directory, config.slot)
    while menu.getState() ~= menu.STATE.Running do
        coroutine.yield()
    end
    -- Let the active cells, their scripts and the background loading settle before the first save.
    waitSeconds(config.settleSeconds)
    local description = 'save benchmark ' .. config.size
    local slot = 'save_benchmark_' .. config.size .. '.omwsave'
    -- The first save creates the file and pays one-time costs, the report skips it.
    for index = 0, config.saves do
        timedSave(index, description, slot)
        waitSeconds(config.spacingSeconds)
    end
    print('SAVE_BENCHMARK done')
    menu.quit()
end

local routine = coroutine.create(run)

return {
    engineHandlers = {
        onFrame = function()
            if coroutine.status(routine) ~= 'dead' then
                local ok, message = coroutine.resume(routine)
                if not ok then
                    print('SAVE_BENCHMARK error ' .. tostring(message))
                    menu.quit()
                end
            end
        end,
    },
}
