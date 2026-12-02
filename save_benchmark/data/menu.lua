local core = require('openmw.core')
local menu = require('openmw.menu')
local testing = require('testing_util')

-- run_save_benchmark.py writes the parameters of a run into save_benchmark_config.lua, as integration_tests.py writes
-- test_config.lua; a missing value keeps its default.
local hasConfig, config = pcall(require, 'save_benchmark_config')
if not hasConfig then
    config = {}
end

-- Timed saves per size. With these the standard error of the median difference between two binaries, each run twice
-- in one CI job, is about 1.5 % or less of the blocked time and of the cells interval (or below 1 ms), measured over
-- four CI runs on 2026-11-17. More saves at 64 MiB would push a comparison of eight binaries past an hour.
local SAVES = { ['1 MiB'] = 30, ['4 MiB'] = 30, ['16 MiB'] = 20, ['64 MiB'] = 15 }
for size, count in pairs(config.saves or {}) do
    SAVES[size] = count
end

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

-- Ordinary frames recorded before every save; the saving frame and the one after it are compared with their median.
local FRAMES_BEFORE = config.framesBefore or 10

-- Seconds after every save, and before every interval of the repeated saves, plus as many per MiB, for the previous
-- write, which may run in another thread, and the disk's writeback to finish. On tmpfs only the write counts, and
-- 0.1 + 0.005 per MiB and 0.25 + 0.005 per MiB do.
local PAUSE = config.pause or { seconds = 0.5, perMiB = 0.03 }
local REPEAT_PAUSE = config.repeatPause or { seconds = 2, perMiB = 0.05 }

local function pauseFor(pause, size)
    return pause.seconds + pause.perMiB * tonumber(size:match('^(%d+)'))
end

-- The time of this frame and of the next count frames, all taken at the same point of the frame.
local function frameTimes(count)
    local times = { core.getRealTime() }
    for _ = 1, count do
        coroutine.yield()
        times[#times + 1] = core.getRealTime()
    end
    return times
end

local function medianInterval(times)
    local intervals = {}
    for i = 2, #times do
        intervals[#intervals + 1] = times[i] - times[i - 1]
    end
    table.sort(intervals)
    local middle = math.floor(#intervals / 2)
    if #intervals % 2 == 1 then
        return intervals[middle + 1]
    end
    return (intervals[middle] + intervals[middle + 1]) / 2
end

local function timedSave(size, index, description, slot, options)
    local before = frameTimes(FRAMES_BEFORE)
    local start = core.getRealTime()
    menu.saveGame(description, slot, options)
    local finish = core.getRealTime()
    print(string.format('SAVE_BENCHMARK save size=%s index=%d start=%.6f end=%.6f', size, index, start, finish))
    local after = frameTimes(2)
    print(
        string.format(
            'SAVE_BENCHMARK frames size=%s index=%d before_ms=%.3f saving_ms=%.3f after_ms=%.3f',
            size,
            index,
            medianInterval(before) * 1000,
            (after[2] - before[#before]) * 1000,
            (after[3] - after[2]) * 1000
        )
    )
end

-- With changing, a part of the cells changes before every save; without, every save saves the same state. With async,
-- the file is written in the background (menu.SAVE_MODE.Async); a build without save modes writes it before saveGame
-- returns. The async tests are not named "save benchmark", so the default filter of the runner leaves them out.
local function registerSaveTest(size, changing, async)
    -- The label tells the tests apart in the log, the report and the save file name. Test filters are Lua patterns, so
    -- it has no magic characters.
    local label = size .. (changing and ' changing' or '') .. (async and ' async' or '')
    local options = async and { mode = menu.SAVE_MODE and menu.SAVE_MODE.Async } or nil
    local name = (async and 'async ' or '') .. 'save benchmark ' .. size .. (changing and ' changing' or '')
    testing.registerMenuTest(name, function()
        menu.newGame({ bypass = true })
        coroutine.yield()
        testing.runGlobalTest('generate ' .. size)
        waitFrames(10)
        local description = 'save benchmark ' .. label
        local slot = description:gsub(' ', '_') .. '.omwsave'
        local spacing = pauseFor(PAUSE, size)
        -- The first save creates the file and pays one-time costs, the report skips it.
        for index = 0, SAVES[size] do
            if changing then
                testing.runGlobalTest('change ' .. size)
            end
            timedSave(label, index, description, slot, options)
            waitSeconds(spacing)
        end
        menu.loadGame(menu.getCurrentSaveDir(), slot)
        waitFrames(5)
        testing.runGlobalTest('verify ' .. size)
    end)
end

-- A save right after loading one, with a part of the cells changed in between, then loaded again: the cells a save has
-- not changed since loading may be written as the loaded file has them.
local function registerReloadTest(size)
    local label = size .. ' reloading'
    testing.registerMenuTest('save benchmark ' .. label, function()
        menu.newGame({ bypass = true })
        coroutine.yield()
        testing.runGlobalTest('generate ' .. size)
        waitFrames(10)
        local description = 'save benchmark ' .. label
        local slot = description:gsub(' ', '_') .. '.omwsave'
        timedSave(label, 0, description, slot)
        menu.loadGame(menu.getCurrentSaveDir(), slot)
        waitFrames(5)
        testing.runGlobalTest('change ' .. size)
        timedSave(label, 1, description, slot)
        menu.loadGame(menu.getCurrentSaveDir(), slot)
        waitFrames(5)
        testing.runGlobalTest('verify ' .. size)
    end)
end

-- Saves started this many seconds after the previous one returned, 0 meaning the next frame, as a player saving again
-- and again does. A save may start while the previous one is still written.
local REPEAT_INTERVALS = { 0, 0.1, 0.25, 0.5, 1 }
local REPEATED_SAVES = config.repeatedSaves or 10

-- Not named "save benchmark", so the default filter of the runner leaves it out.
local function registerRepeatedTest(size)
    testing.registerMenuTest('repeated saves ' .. size, function()
        menu.newGame({ bypass = true })
        coroutine.yield()
        testing.runGlobalTest('generate ' .. size)
        waitFrames(10)
        local slot
        for _, interval in ipairs(REPEAT_INTERVALS) do
            local label = string.format('%s every %d ms', size, math.floor(interval * 1000 + 0.5))
            local description = 'save benchmark ' .. label
            slot = description:gsub(' ', '_') .. '.omwsave'
            waitSeconds(pauseFor(REPEAT_PAUSE, size))
            -- The first save creates the file and pays one-time costs, the report skips it.
            for index = 0, REPEATED_SAVES do
                local start = core.getRealTime()
                menu.saveGame(description, slot)
                local finish = core.getRealTime()
                print(
                    string.format(
                        'SAVE_BENCHMARK save size=%s index=%d start=%.6f end=%.6f',
                        label,
                        index,
                        start,
                        finish
                    )
                )
                if interval == 0 then
                    coroutine.yield()
                else
                    waitSeconds(interval)
                end
            end
        end
        menu.loadGame(menu.getCurrentSaveDir(), slot)
        waitFrames(5)
        testing.runGlobalTest('verify ' .. size)
    end)
end

for _, size in ipairs({ '1 MiB', '4 MiB', '16 MiB', '64 MiB' }) do
    registerSaveTest(size, false, false)
    registerSaveTest(size, true, false)
    registerSaveTest(size, false, true)
    registerReloadTest(size)
    registerRepeatedTest(size)
end

return {
    engineHandlers = {
        onFrame = testing.makeUpdateMenu(),
    },
    eventHandlers = testing.menuEventHandlers,
}
