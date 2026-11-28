local core = require('openmw.core')
local menu = require('openmw.menu')
local testing = require('testing_util')

-- Timed saves per size. With these the standard error of the median difference between two binaries, each run twice
-- in one CI job, is about 1.5 % or less of the blocked time and of the cells interval (or below 1 ms), measured over
-- four CI runs on 2026-11-17. More saves at 64 MiB would push a comparison of eight binaries past an hour.
local SAVES = { ['1 MiB'] = 30, ['4 MiB'] = 30, ['16 MiB'] = 20, ['64 MiB'] = 15 }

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
local FRAMES_BEFORE = 60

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

local function timedSave(size, index, description, slot)
    local before = frameTimes(FRAMES_BEFORE)
    local start = core.getRealTime()
    menu.saveGame(description, slot)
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

-- With changing, a part of the cells changes before every save; without, every save saves the same state.
local function registerSaveTest(size, changing)
    -- The label tells the tests apart in the log, the report and the save file name. Test filters are Lua patterns, so
    -- it has no magic characters.
    local label = size .. (changing and ' changing' or '')
    testing.registerMenuTest('save benchmark ' .. label, function()
        menu.newGame({ bypass = true })
        coroutine.yield()
        testing.runGlobalTest('generate ' .. size)
        waitFrames(10)
        local description = 'save benchmark ' .. label
        local slot = description:gsub(' ', '_') .. '.omwsave'
        -- Leave the previous write, which may run in another thread, and the disk's writeback time to finish.
        local spacing = 0.5 + 0.03 * tonumber(size:match('^(%d+)'))
        -- The first save creates the file and pays one-time costs, the report skips it.
        for index = 0, SAVES[size] do
            if changing then
                testing.runGlobalTest('change ' .. size)
            end
            timedSave(label, index, description, slot)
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

for _, size in ipairs({ '1 MiB', '4 MiB', '16 MiB', '64 MiB' }) do
    registerSaveTest(size, false)
    registerSaveTest(size, true)
    registerReloadTest(size)
end

return {
    engineHandlers = {
        onFrame = testing.makeUpdateMenu(),
    },
    eventHandlers = testing.menuEventHandlers,
}
