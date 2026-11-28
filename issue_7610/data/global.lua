-- Benchmark scenario for https://gitlab.com/OpenMW/openmw/-/work_items/7610 (ObjectPaging::blacklistObject scans the
-- whole paging cache) and MR !5665. Phases are counted in frames: travel -> still -> blacklist -> quit.
--
-- travel:    the player is teleported along a route of exterior stops (each stop is a cell grid change) and stays
--            stopFrames frames at each one. Builds up the object paging cache (Object Chunk Count in the OSG stats)
--            the way moving around the world does, and measures cell grid changes with whatever blacklistObject calls
--            the content makes on its own.
-- still:     the player hovers over the final stop, nothing happens. Baseline for the blacklist phase.
-- blacklist: every period frames, setScale (x1.001) on the next batch of distinct static references of the active
--            grid. World::scaleObject calls ObjectPaging::blacklistObject for every one of them; each refnum is
--            blacklisted only once, so every call does the cache work (full scan on master, key lookups on !5665).
--
-- Markers "issue_7610 phase=<name>" in openmw.log are used by run_benchmark.sh to attach perf. Per-frame real time
-- deltas are measured here (core.getRealTime) and printed as one summary line per phase; the OSG stats file has the
-- engine-side frame durations.

local core = require('openmw.core')
local types = require('openmw.types')
local util = require('openmw.util')
local world = require('openmw.world')

-- Per-run parameters written by run_benchmark.sh into the run's data-local directory.
local config = require('scripts.issue_7610_config')

local cellSize = 8192

local frame = 0
local phaseIndex = 0
local phaseEnd = 0
local phaseStart = 0
local phaseRealStart = 0
local lastRealTime = nil
local deltas = {}

local stops = {}
local stopIndex = 0
local nextStopFrame = 0

local statics = {}
local nextStatic = 1
local batchesDone = 0
local scaled = 0
local batchFrames = {}

local function player()
    return world.players[1]
end

local function stopPosition(cellX, cellY)
    return util.vector3(cellX * cellSize + cellSize / 2, cellY * cellSize + cellSize / 2, config.z)
end

-- Route waypoints (cell coordinates) are connected by straight lines; a stop every config.step cells along each line.
local function buildStops()
    local route = config.route
    table.insert(stops, stopPosition(route[1][1], route[1][2]))
    for i = 2, #route do
        local ax, ay = route[i - 1][1], route[i - 1][2]
        local bx, by = route[i][1], route[i][2]
        local length = math.max(math.abs(bx - ax), math.abs(by - ay))
        local count = math.max(1, math.ceil(length / config.step))
        for j = 1, count do
            local t = j / count
            local x = math.floor(ax + (bx - ax) * t + 0.5)
            local y = math.floor(ay + (by - ay) * t + 0.5)
            table.insert(stops, stopPosition(x, y))
        end
    end
end

local function percentile(sorted, q)
    local index = math.min(#sorted, math.max(1, math.floor(q * (#sorted - 1) + 0.5) + 1))
    return sorted[index]
end

local function summarize(name, values)
    if #values == 0 then
        return
    end
    local sorted = {}
    local sum = 0
    for i, v in ipairs(values) do
        sorted[i] = v
        sum = sum + v
    end
    table.sort(sorted)
    print(
        string.format(
            'issue_7610 dt_summary phase=%s frames=%d mean_ms=%.3f median_ms=%.3f p95_ms=%.3f p99_ms=%.3f max_ms=%.3f'
                .. ' sum_s=%.3f',
            name,
            #values,
            sum / #values * 1000,
            percentile(sorted, 0.5) * 1000,
            percentile(sorted, 0.95) * 1000,
            percentile(sorted, 0.99) * 1000,
            sorted[#sorted] * 1000,
            sum
        )
    )
end

-- Statics of the active grid around the player (3x3 cells for the default cell grid), from content files only
-- (refnums without a content file are never blacklisted). Order is the cell store order, so it is the same in
-- every run.
local function collectStatics()
    local cell = player().cell
    local result = {}
    for dx = -1, 1 do
        for dy = -1, 1 do
            local c = world.getExteriorCell(cell.gridX + dx, cell.gridY + dy)
            for _, object in ipairs(c:getAll(types.Static)) do
                if object.contentFile ~= nil and object.enabled then
                    table.insert(result, object)
                end
            end
        end
    end
    return result
end

local function phaseRecord()
    return config.phases[phaseIndex]
end

local function endPhase()
    local phase = phaseRecord()
    if phase == nil then
        return
    end
    summarize(phase.name, deltas)
    if phase.name == 'blacklist' then
        -- dt of the frames in which the batches were issued and of the following ones: the delayed actions (and with
        -- them blacklistObject) run in LuaManager::synchronizedUpdate, i.e. the cost lands in one of these frames.
        for offset = 0, 2 do
            local values = {}
            for _, f in ipairs(batchFrames) do
                local d = deltas[f - phaseStart + offset + 1]
                if d ~= nil then
                    table.insert(values, d)
                end
            end
            summarize(string.format('blacklist_batch+%d', offset), values)
        end
        print(string.format('issue_7610 blacklist_done batches=%d scaled=%d statics=%d', batchesDone, scaled, #statics))
    end
    print(
        string.format(
            'issue_7610 phase_end phase=%s frames=%d real_s=%.3f',
            phase.name,
            frame - phaseStart,
            core.getRealTime() - phaseRealStart
        )
    )
end

local function startPhase(index)
    endPhase()
    phaseIndex = index
    local phase = phaseRecord()
    local p = player()
    print(
        string.format(
            'issue_7610 phase=%s frame=%d position=%s cell=%s',
            phase and phase.name or 'end',
            frame,
            tostring(p.position),
            tostring(p.cell and p.cell.id)
        )
    )
    deltas = {}
    phaseStart = frame
    phaseRealStart = core.getRealTime()
    if phase == nil then
        core.quit()
        return
    end
    if phase.name == 'travel' then
        phaseEnd = frame + #stops * config.stopFrames
        stopIndex = 0
        nextStopFrame = frame
    else
        phaseEnd = frame + phase.frames
    end
    if phase.name == 'blacklist' then
        statics = collectStatics()
        print(string.format('issue_7610 blacklist_statics count=%d', #statics))
    end
    p:sendEvent('Issue7610Phase', { name = phase.name })
end

local function travel()
    if frame < nextStopFrame or stopIndex >= #stops then
        return
    end
    stopIndex = stopIndex + 1
    nextStopFrame = frame + config.stopFrames
    player():teleport('', stops[stopIndex])
    if stopIndex % 10 == 1 or stopIndex == #stops then
        print(string.format('issue_7610 stop index=%d of=%d frame=%d to=%s', stopIndex, #stops, frame,
            tostring(stops[stopIndex])))
    end
end

local function blacklist()
    local relative = frame - phaseStart
    -- No batch in the phase's first frame: collectStatics runs there.
    if relative == 0 or relative % config.period ~= 0 or batchesDone >= config.batches then
        return
    end
    if nextStatic + config.batch - 1 > #statics then
        return
    end
    for i = nextStatic, nextStatic + config.batch - 1 do
        local object = statics[i]
        object:setScale(object.scale * 1.001)
        scaled = scaled + 1
    end
    nextStatic = nextStatic + config.batch
    batchesDone = batchesDone + 1
    table.insert(batchFrames, frame)
end

local function onUpdate()
    frame = frame + 1
    local now = core.getRealTime()
    if lastRealTime ~= nil then
        table.insert(deltas, now - lastRealTime)
    end
    lastRealTime = now
    if frame == 1 then
        -- Clear weather in every region the route crosses, so rain, ash storms and blight do not differ between runs.
        local clear = core.weather.records['Clear']
        for _, region in ipairs(core.regions.records) do
            core.weather.changeWeather(region.id, clear)
        end
        buildStops()
        print(string.format('issue_7610 stops count=%d', #stops))
        startPhase(1)
        return
    end
    if frame >= phaseEnd then
        startPhase(phaseIndex + 1)
        if phaseRecord() == nil then
            return
        end
    end
    local phase = phaseRecord()
    if phase.name == 'travel' then
        travel()
    elseif phase.name == 'blacklist' then
        blacklist()
    end
end

return {
    engineHandlers = {
        onUpdate = onUpdate,
    },
}
