local core = require('openmw.core')
local menu = require('openmw.menu')
local ui = require('openmw.ui')
local common = require('lua_api_probe.common')
local snapshot = require('lua_api_probe.snapshot')

local config = common.config
local finishedCells = {}
local surfaceDone = false

local function frames(count)
    for _ = 1, count do
        coroutine.yield()
    end
end

local function waitFor(condition, maxFrames)
    for _ = 1, maxFrames do
        if condition() then
            return true
        end
        coroutine.yield()
    end
    return condition()
end

local function stateName(state)
    for name, value in pairs(menu.STATE) do
        if value == state then
            return name
        end
    end
    return tostring(state)
end

local function expectState(state, what)
    if not waitFor(function() return menu.getState() == state end, 600) then
        error(string.format('%s: the menu state is %s, expected %s', what, stateName(menu.getState()),
            stateName(state)))
    end
end

local function startNewGame()
    menu.newGame({ bypass = true })
    coroutine.yield()
    expectState(menu.STATE.Running, 'new game')
    frames(2)
end

local function save(description)
    menu.saveGame(description)
    local dir = menu.getCurrentSaveDir()
    for slot, info in pairs(menu.getSaves(dir)) do
        if info.description == description then
            return dir, slot
        end
    end
    error('save is not found: ' .. description)
end

local function load(dir, slot)
    menu.loadGame(dir, slot)
    frames(5)
    expectState(menu.STATE.Running, 'load')
    frames(2)
end

local function failLoad()
    local dir, slot = save('probe failed load')
    menu.loadGame(dir, slot)
    menu.deleteGame(dir, slot)
    coroutine.yield()
    expectState(menu.STATE.NoGame, 'failed load')
    frames(2)
end

local function killPlayer()
    core.sendGlobalEvent('probeKillPlayer')
    expectState(menu.STATE.Ended, 'killed player')
end

local globalResults = {}
local nextGlobalToken = 0

-- Runs the helper of global.lua with that name in the global context and returns its result.
local function callGlobal(name, data)
    nextGlobalToken = nextGlobalToken + 1
    local token = nextGlobalToken
    core.sendGlobalEvent('probeGlobalHelper', { name = name, data = data, token = token })
    if not waitFor(function() return globalResults[token] ~= nil end, 600) then
        error('no answer from the global helper ' .. name)
    end
    local result = globalResults[token]
    globalResults[token] = nil
    if result.error ~= nil then
        error(result.error)
    end
    return result.value
end

-- What menu cells get as probe: the events a value can be kept across.
local helpers = {
    context = 'menu',
    frames = frames,
    newGame = startNewGame,
    save = save,
    load = function()
        load(save('probe load'))
    end,
    failLoad = failLoad,
    killPlayer = killPlayer,
    global = callGlobal,
    loadSlot = load,
}

-- Everything the menu, global and player contexts can read about the session; the global and player parts only
-- while a game runs.
function helpers.snapshot()
    local values = snapshot.menu()
    if menu.getState() ~= menu.STATE.NoGame then
        for _, name in ipairs({ 'snapshot', 'player.snapshot' }) do
            for key, value in pairs(callGlobal(name)) do
                values[key] = value
            end
        end
    end
    return values
end

-- Prints a note per differing key; returns their number and names.
function helpers.diff(before, after)
    return snapshot.diff(before, after, helpers.note)
end

-- Runs the action of changes.npc with that name on an NPC next to the player, spawned on the first call in a game.
function helpers.npc(name, data)
    if callGlobal('spawnNpc') then
        frames(5)
    end
    return callGlobal('npc.' .. name, data)
end

-- Makes the change of changes.lua with that name in the global or player context.
function helpers.change(context, name)
    return callGlobal(context == 'player' and 'player.change' or 'change', name)
end

-- The states a menu script can bring the game into before a cell runs. The cell runs in the frame the setup returns.
local states = {
    noGame = function()
        if menu.getState() ~= menu.STATE.NoGame then
            error('a game exists already: ' .. stateName(menu.getState()))
        end
    end,
    running = startNewGame,
    failedLoad = function()
        startNewGame()
        failLoad()
    end,
    deadPlayer = function()
        startNewGame()
        killPlayer()
    end,
    mainMenuOverGame = function()
        startNewGame()
        ui._setUiModeStack({ 'MainMenu' })
        frames(2)
    end,
    newGameRequested = function()
        startNewGame()
        menu.newGame({ bypass = true })
    end,
    -- A new game with character generation; content without it (example-suite) gives a running game.
    chargen = function()
        menu.newGame()
        coroutine.yield()
        expectState(menu.STATE.Running, 'new game with character generation')
        frames(30)
    end,
    loadRequested = function()
        startNewGame()
        local dir, slot = save('probe load')
        menu.loadGame(dir, slot)
    end,
}

local function runRemoteCell(index, cell)
    finishedCells[index] = nil
    local ok, err = pcall(core.sendGlobalEvent, 'probeRunCell', { index = index })
    if not ok then
        print('PROBE_RESULT', cell.id, 'not_run', common.oneLine(err))
        return
    end
    if not waitFor(function() return finishedCells[index] end, config.remoteFrames or 600) then
        print('PROBE_RESULT', cell.id, 'not_run', 'no answer from the ' .. cell.context .. ' context')
    end
end

-- Lets config.frames frames pass after the cell, then prints the menu state and whether the simulation time advances
-- during one more second. A load in between may set the simulation time back.
local function watch(cell)
    frames(config.frames or 30)
    local simulationTime = core.getSimulationTime()
    local realTime = core.getRealTime()
    while core.getRealTime() - realTime < 1 do
        coroutine.yield()
    end
    local advancing = core.getSimulationTime() > simulationTime
    print('PROBE_AFTER', cell.id, stateName(menu.getState()), advancing and 'advancing' or 'still')
end

local function runCells()
    for index, cell in ipairs(config.cells) do
        print('PROBE_START', cell.id)
        local setup = states[cell.state]
        local ok, err = false, 'unknown state ' .. tostring(cell.state)
        if setup ~= nil then
            ok, err = pcall(setup)
        end
        if not ok then
            print('PROBE_RESULT', cell.id, 'setup_failed', common.oneLine(err))
        else
            if cell.context == 'menu' then
                common.runCell(cell, helpers)
            elseif cell.context ~= 'load' then
                -- The load script ran the load cells at startup.
                runRemoteCell(index, cell)
            end
            watch(cell)
        end
        print('PROBE_DONE', cell.id)
    end
end

local function dumpSurface()
    common.dumpSurface('menu')
    startNewGame()
    core.sendGlobalEvent('probeDumpSurface')
    if not waitFor(function() return surfaceDone end, 600) then
        print('PROBE_ERROR', 'no surface from the global and player contexts')
    end
end

local main = coroutine.create(function()
    if config.mode == 'cells' then
        runCells()
    elseif config.mode == 'surface' then
        dumpSurface()
    end
    print('PROBE_FINISHED')
    core.quit()
end)

return {
    engineHandlers = {
        onFrame = function()
            if coroutine.status(main) == 'dead' then
                return
            end
            local ok, err = coroutine.resume(main)
            if not ok then
                print('PROBE_ERROR', common.oneLine(err))
                core.quit()
            end
        end,
    },
    eventHandlers = {
        probeCellFinished = function(data)
            finishedCells[data.index] = true
        end,
        probeSurfaceDone = function()
            surfaceDone = true
        end,
        probeGlobalHelperDone = function(data)
            globalResults[data.token] = data
        end,
    },
}
