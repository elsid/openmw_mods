-- A random walk over the menu API: new games, saves, loads, loads of a save deleted in
-- the same frame, deletions, the player's death and waits of 0 to 3 frames, in an order a seed decides. A model
-- predicts the menu state and the number of saves; the walk stops at the first step where the engine disagrees, or
-- where a running game doesn't advance. Run from a menu cell: return require('lua_api_probe.walk').run(probe, seed, n)
local core = require('openmw.core')
local menu = require('openmw.menu')

local M = {}

local function makeRandom(seed)
    local state = seed % 2147483647
    if state <= 0 then
        state = state + 2147483646
    end
    return function(n)
        state = state * 16807 % 2147483647
        return state % n + 1
    end
end

local function countSaves()
    local count = 0
    for _, saves in pairs(menu.getAllSaves()) do
        for _ in pairs(saves) do
            count = count + 1
        end
    end
    return count
end

local function stateName(state)
    for name, value in pairs(menu.STATE) do
        if value == state then
            return name
        end
    end
    return tostring(state)
end

local function advancing()
    local simulationTime = core.getSimulationTime()
    local realTime = core.getRealTime()
    while core.getRealTime() - realTime < 0.5 do
        coroutine.yield()
    end
    return core.getSimulationTime() > simulationTime
end

function M.run(probe, seed, steps)
    local random = makeRandom(seed)
    local model = {
        state = 'Running',
        saves = countSaves(),
        -- (dir, slot) of the saves the walk made and didn't delete
        slots = {},
        -- set by a failed load: the error box keeps the next new game paused (a known bug); a request made from a
        -- running game closes the box
        knownPaused = false,
        -- requests of this frame
        newGame = false,
        load = nil,
    }
    local log = {}
    local nextSave = 0

    local function step(text)
        table.insert(log, text)
    end

    -- The engine applies the requests of a frame after it: a new game first, then a load.
    local function settle(frames)
        if model.newGame or model.load ~= nil then
            local fromRunning = model.state == 'Running'
            if model.load ~= nil then
                model.state = model.load.deleted and 'NoGame' or 'Running'
            else
                model.state = 'Running'
            end
            if model.load ~= nil and model.load.deleted then
                model.knownPaused = true
            elseif fromRunning then
                model.knownPaused = false
            end
            model.newGame = false
            model.load = nil
            frames = math.max(frames, 5)
        end
        probe.frames(frames)
    end

    local function check(where)
        local state = stateName(menu.getState())
        if state ~= model.state then
            return string.format('%s: state %s, model %s', where, state, model.state)
        end
        local saves = countSaves()
        if saves ~= model.saves then
            return string.format('%s: %d saves, model %d', where, saves, model.saves)
        end
        if state == 'Running' and not model.knownPaused and not advancing() then
            return where .. ': the running game does not advance'
        end
    end

    local actions = {
        function()
            step('newGame')
            menu.newGame({ bypass = true })
            model.newGame = true
        end,
        function()
            nextSave = nextSave + 1
            local description = string.format('walk %d %d', seed, nextSave)
            step('save')
            local ok = pcall(menu.saveGame, description)
            local expected = model.state == 'Running'
            if ok ~= expected then
                local function word(saved)
                    return saved and 'saved' or 'refused'
                end
                return string.format('save: %s, model %s', word(ok), word(expected))
            end
            if ok then
                local dir = menu.getCurrentSaveDir()
                for slot, info in pairs(menu.getSaves(dir)) do
                    if info.description == description then
                        table.insert(model.slots, { dir = dir, slot = slot })
                        model.saves = model.saves + 1
                    end
                end
            end
        end,
        function()
            if #model.slots == 0 then
                return
            end
            local save = model.slots[random(#model.slots)]
            step('load')
            menu.loadGame(save.dir, save.slot)
            model.load = { deleted = false }
        end,
        function()
            if #model.slots == 0 then
                return
            end
            local index = random(#model.slots)
            local save = table.remove(model.slots, index)
            step('loadDeleted')
            menu.loadGame(save.dir, save.slot)
            menu.deleteGame(save.dir, save.slot)
            model.saves = model.saves - 1
            model.load = { deleted = true }
        end,
        function()
            if #model.slots == 0 or model.load ~= nil then
                return
            end
            local save = table.remove(model.slots, random(#model.slots))
            step('delete')
            menu.deleteGame(save.dir, save.slot)
            model.saves = model.saves - 1
        end,
        function()
            if model.state ~= 'Running' or model.newGame or model.load ~= nil or model.knownPaused then
                return
            end
            step('killPlayer')
            probe.killPlayer()
            model.state = 'Ended'
        end,
    }

    for i = 1, steps do
        local problem = actions[random(#actions)]()
        -- With no wait, the next action comes in the same frame.
        local frames = random(4) - 1
        if problem == nil and frames > 0 then
            step('wait' .. frames)
            settle(frames)
            problem = check(string.format('step %d', i))
        end
        if problem ~= nil then
            probe.note(string.format('seed %d: %s after %s', seed, problem, table.concat(log, ' ')))
            return 'disagrees', problem
        end
    end
    settle(1)
    local problem = check('end')
    if problem ~= nil then
        probe.note(string.format('seed %d: %s after %s', seed, problem, table.concat(log, ' ')))
        return 'disagrees', problem
    end
    return 'agrees', #log
end

return M
