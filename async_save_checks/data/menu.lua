-- Menu script of the save checks: run_async_save_checks.py puts it in place of menu.lua in a copy of the test_lua_api
-- suite. Each check asserts what a synchronous save gives and prints what it saw as "CHECK ..." lines.

local core = require('openmw.core')
local menu = require('openmw.menu')
local testing = require('testing_util')
local ui = require('openmw.ui')

-- A background save: the save mode where menu.saveGame has one, else the flag of its earlier revisions; a build with
-- neither ignores both and saves synchronously
local asyncSave = { mode = menu.SAVE_MODE and menu.SAVE_MODE.Async, async = true }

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

local function waitUntil(condition, seconds)
    local deadline = core.getRealTime() + seconds
    while not condition() and core.getRealTime() < deadline do
        coroutine.yield()
    end
end

local function getSaves(dir)
    local ok, saves = pcall(menu.getSaves, dir)
    if ok then
        return saves
    end
    return {}
end

local function listSlots(dir, description)
    local slots = {}
    for slot, save in pairs(getSaves(dir)) do
        if save.description == description then
            table.insert(slots, slot)
        end
    end
    table.sort(slots)
    return slots
end

local function isListed(dir, description)
    return #listSlots(dir, description) > 0
end

local function startGame()
    menu.newGame({ bypass = true })
    coroutine.yield()
    -- The save of the character that makes its directory known
    menu.saveGame('first save')
    return menu.getCurrentSaveDir()
end

testing.setSetupGlobalTest(function()
    menu.newGame({ bypass = true })
    coroutine.yield()
end)

-- run_async_save_checks.py copies this save into the character directory "failing", next to a non-empty
-- directory "saving.tmp" where a save is written before it replaces the save file, so every save of that character
-- fails to be written
testing.registerMenuTest('save check: make the save of the character whose saves fail', function()
    menu.newGame({ bypass = true })
    coroutine.yield()
    menu.saveGame('start')
    print('CHECK save directory:', menu.getCurrentSaveDir())
end)

testing.registerMenuTest('save check: async save with the main menu open', function()
    local dir = startGame()
    ui._setUiModeStack({ 'MainMenu' })
    waitFrames(3)
    print('CHECK ui modes at the save:', table.concat(ui._getUiModeStack(), ','))
    menu.saveGame('menu open save', nil, asyncSave)
    waitUntil(function() return isListed(dir, 'menu open save') end, 5)
    local listedWhileOpen = isListed(dir, 'menu open save')
    print('CHECK listed within 5 s with the main menu open:', listedWhileOpen)
    ui._setUiModeStack({})
    waitUntil(function() return isListed(dir, 'menu open save') end, 5)
    print('CHECK listed within 5 s after the main menu is closed:', isListed(dir, 'menu open save'))
    testing.expectEqual(listedWhileOpen, true, 'listed with the main menu open')
end)

testing.registerMenuTest('save check: quick save key with the main menu open', function()
    local dir = startGame()
    ui._setUiModeStack({ 'MainMenu' })
    waitFrames(3)
    print('CHECK ui modes at the key presses:', table.concat(ui._getUiModeStack(), ','))
    -- run_async_save_checks.py presses the quick save key three times when it sees this line
    print('CHECK ready for the quick save key')
    waitSeconds(9)
    local listedWhileOpen = #listSlots(dir, 'Quicksave')
    print('CHECK quick saves listed with the main menu open:', listedWhileOpen)
    ui._setUiModeStack({})
    waitSeconds(2)
    local slots = listSlots(dir, 'Quicksave')
    print('CHECK quick saves listed after the main menu is closed:', #slots, table.concat(slots, ', '))
    testing.expectEqual(listedWhileOpen, 1, 'quick saves listed with the main menu open')
    testing.expectEqual(#slots, 1, 'quick saves listed after the main menu is closed')
end)

testing.registerMenuTest('save check: two new saves with the same description', function()
    local dir = startGame()
    menu.saveGame('same description', nil, asyncSave)
    menu.saveGame('same description', nil, asyncSave)
    waitUntil(function() return isListed(dir, 'same description') end, 20)
    waitSeconds(8)
    local slots = listSlots(dir, 'same description')
    print('CHECK saves listed:', #slots, table.concat(slots, ', '))
    testing.expectEqual(#slots, 2, 'saves listed')
end)

testing.registerMenuTest('save check: load right after overwriting a save', function()
    local dir = startGame()
    waitFrames(30)
    menu.saveGame('first state')
    local slot = listSlots(dir, 'first state')[1]
    local firstTime = core.getGameTime()
    waitFrames(120)
    local secondTime = core.getGameTime()
    menu.saveGame('second state', slot, asyncSave)
    menu.loadGame(dir, slot)
    waitFrames(3)
    local loadedTime = core.getGameTime()
    waitUntil(function() return isListed(dir, 'second state') end, 20)
    print('CHECK game time at the first save:', firstTime)
    print('CHECK game time at the second save:', secondTime)
    print('CHECK game time after the load:', loadedTime)
    print('CHECK description of the slot after the load:', getSaves(dir)[slot].description)
    testing.expectGreaterOrEqual(loadedTime, secondTime, 'game time after the load')
end)

testing.registerMenuTest('save check: quit right after the first save', function()
    menu.newGame({ bypass = true })
    coroutine.yield()
    menu.saveGame('quit save', nil, asyncSave)
    print('CHECK save directory:', menu.getCurrentSaveDir())
end)

testing.registerMenuTest('save check: first save that fails to be written', function()
    menu.newGame({ bypass = true })
    coroutine.yield()
    -- run_async_save_checks.py makes the rename of the temporary file fail for this check
    menu.saveGame('failing save', nil, asyncSave)
    waitSeconds(2)
    print('CHECK save directory:', menu.getCurrentSaveDir())
    print('CHECK listed:', isListed(menu.getCurrentSaveDir(), 'failing save'))
end)

local function saveWithFailure(hudVisible)
    menu.newGame({ bypass = true })
    coroutine.yield()
    ui._setHudVisibility(hudVisible)
    waitFrames(3)
    print('CHECK HUD visible:', ui._isHudVisible())
    -- run_async_save_checks.py makes the rename of the temporary file fail for these checks
    menu.saveGame('failing save')
    waitSeconds(2)
    -- run_async_save_checks.py takes a screenshot when it sees this line
    print('CHECK ready for the screenshot')
    waitSeconds(2)
    ui._setHudVisibility(true)
end

testing.registerMenuTest('save check: failed save with the HUD shown', function()
    saveWithFailure(true)
end)

testing.registerMenuTest('save check: failed save with the HUD hidden', function()
    saveWithFailure(false)
end)

testing.registerMenuTest('save check: save that fails to open its temporary file', function()
    -- The character directory "failing" has a non-empty directory where the temporary file goes
    menu.loadGame('failing', 'start.omwsave')
    waitFrames(3)
    menu.saveGame('new save')
    waitSeconds(2)
    print('CHECK ready for the screenshot')
    waitSeconds(2)
end)

local function isPausedByDialog()
    return #ui._getUiModeStack() == 0 and core.isWorldPaused()
end

testing.registerMenuTest('save check: second save that fails to be written', function()
    -- Every save of the character "failing" fails, as on a full disk
    menu.loadGame('failing', 'start.omwsave')
    waitFrames(3)
    menu.saveGame('first failing save')
    waitSeconds(1)
    print('CHECK paused by a dialog after the first failed save:', isPausedByDialog())
    -- A load closes the dialog of the first failure, as its OK button does
    menu.loadGame('failing', 'start.omwsave')
    waitFrames(3)
    print('CHECK paused by a dialog after the load:', isPausedByDialog())
    menu.saveGame('second failing save')
    waitSeconds(2)
    local pausedAfterSecond = isPausedByDialog()
    print('CHECK paused by a dialog after the second failed save:', pausedAfterSecond)
    print('CHECK ready for the screenshot')
    waitSeconds(2)
    testing.expectEqual(pausedAfterSecond, true, 'dialog after the second failed save')
end)

testing.registerMenuTest('save check: two saves that fail to be written together', function()
    menu.loadGame('failing', 'start.omwsave')
    waitFrames(3)
    menu.saveGame('first failing save', nil, asyncSave)
    menu.saveGame('second failing save', nil, asyncSave)
    waitSeconds(2)
    print('CHECK paused by a dialog after two failed saves:', isPausedByDialog())
    print('CHECK ready for the screenshot')
    waitSeconds(2)
end)

testing.registerMenuTest('save check: save with a name too long for a file', function()
    local dir = startGame()
    local description = string.rep('a', 300)
    menu.saveGame(description)
    waitSeconds(1)
    local listed = isListed(dir, description)
    print('CHECK save with a name of 300 characters listed for a character whose saves are written:', listed)
    print('CHECK first save still listed:', isListed(dir, 'first save'))
    testing.expectEqual(listed, false, 'listed')
end)

local stateNames = {
    [menu.STATE.NoGame] = 'NoGame',
    [menu.STATE.Running] = 'Running',
    [menu.STATE.Ended] = 'Ended',
}

local function describeGame()
    return string.format('state=%s ui modes=[%s] paused by a dialog=%s', stateNames[menu.getState()],
        table.concat(ui._getUiModeStack(), ','), tostring(isPausedByDialog()))
end

-- Where run_async_save_checks.py clicks at 640x480, read from the screenshots of these checks
local noButton = { x = 340, y = 250 }
local failedSaveOkButton = { x = 320, y = 270 }
-- A dialog that says how many more saves failed is two lines taller, so its button is a line lower
local failedSavesOkButton = { x = 320, y = 285 }

-- A closed dialog leaves the game running for at least a frame, also when the next one opens right after it
local function clickAndCountClosedDialogs(button, seconds)
    local paused = isPausedByDialog()
    if not paused then
        return 0
    end
    local closed = 0
    print('CHECK click at ' .. button.x .. ' ' .. button.y)
    local deadline = core.getRealTime() + seconds
    while core.getRealTime() < deadline do
        coroutine.yield()
        local pausedNow = isPausedByDialog()
        if paused and not pausedNow then
            closed = closed + 1
        end
        paused = pausedNow
    end
    return closed
end

local function killPlayerOfFailingCharacter()
    -- Every save of the character "failing" fails, and the save loaded here is the last one, offered after the death
    menu.loadGame('failing', 'start.omwsave')
    waitFrames(3)
    core.sendGlobalEvent('saveCheckKillPlayer')
    waitUntil(isPausedByDialog, 60)
    print('CHECK after the death:', describeGame())
end

-- run_async_save_checks.py slows the rename of the temporary file down for longer than the death animation, so
-- the async save is still written when the question to load the last save would be asked. A question is a dialog, no
-- save to offer opens the main menu.
local function dieWhileSaving(description)
    menu.saveGame(description, nil, asyncSave)
    core.sendGlobalEvent('saveCheckKillPlayer')
    waitUntil(function() return isPausedByDialog() or ui._getUiModeStack()[1] == 'MainMenu' end, 60)
    print('CHECK after the death:', describeGame())
    print('CHECK the save listed then:', isListed(menu.getCurrentSaveDir(), description))
    -- The dialog or the menu is drawn a little later
    waitSeconds(1)
    print('CHECK ready for the screenshot')
    waitSeconds(1)
    if isPausedByDialog() then
        print('CHECK click at ' .. noButton.x .. ' ' .. noButton.y)
        waitSeconds(2)
    end
end

testing.registerMenuTest('save check: death while the first save is written', function()
    menu.newGame({ bypass = true })
    coroutine.yield()
    dieWhileSaving('pending save')
end)

testing.registerMenuTest('save check: death while a save is written after a listed one', function()
    startGame()
    dieWhileSaving('pending save')
end)

testing.registerMenuTest('save check: answer No to load the last save', function()
    killPlayerOfFailingCharacter()
    waitSeconds(1)
    print('CHECK ready for the screenshot')
    waitSeconds(1)
    print('CHECK click at ' .. noButton.x .. ' ' .. noButton.y)
    waitSeconds(2)
    print('CHECK after the answer No:', describeGame())
    testing.expectEqual(ui._getUiModeStack()[1], 'MainMenu', 'ui mode after the answer No')
end)

testing.registerMenuTest('save check: answer No to load the last save while a failed save waits to be shown', function()
    killPlayerOfFailingCharacter()
    menu.saveGame('failing save', nil, asyncSave)
    waitSeconds(1)
    print('CHECK click at ' .. noButton.x .. ' ' .. noButton.y)
    waitSeconds(2)
    local uiMode = ui._getUiModeStack()[1]
    print('CHECK after the answer No:', describeGame())
    print('CHECK ready for the screenshot')
    waitSeconds(1)
    print('CHECK click at ' .. failedSaveOkButton.x .. ' ' .. failedSaveOkButton.y)
    waitSeconds(3)
    print('CHECK after OK in the dialog of the failed save:', describeGame())
    testing.expectEqual(uiMode, 'MainMenu', 'ui mode after the answer No')
end)

testing.registerMenuTest('save check: delete the only listed save while a new save is written', function()
    local dir = startGame()
    local first = listSlots(dir, 'first save')[1]
    menu.saveGame('new save', nil, asyncSave)
    menu.deleteGame(dir, first)
    waitUntil(function() return isListed(dir, 'new save') end, 5)
    local listed = isListed(dir, 'new save')
    print('CHECK new save listed within 5 s after the delete:', listed)
    print('CHECK current save directory after the delete:', menu.getCurrentSaveDir())
    menu.saveGame('later save')
    local laterDir = menu.getCurrentSaveDir()
    print('CHECK save directory of a later save:', laterDir, 'the one of the first save:', dir)
    testing.expectEqual(listed, true, 'new save listed')
    testing.expectEqual(laterDir, dir, 'save directory of a later save')
end)

testing.registerMenuTest('save check: OK in the dialog of two saves that fail to be written', function()
    menu.loadGame('failing', 'start.omwsave')
    waitFrames(3)
    menu.saveGame('first failing save', nil, asyncSave)
    menu.saveGame('second failing save', nil, asyncSave)
    waitSeconds(2)
    print('CHECK ready for the screenshot')
    waitSeconds(1)
    local closed = clickAndCountClosedDialogs(failedSaveOkButton, 2)
    print('CHECK dialogs closed by a click at OK of a dialog of one failed save:', closed)
    print('CHECK paused by a dialog after it:', isPausedByDialog())
    print('CHECK ready for the screenshot')
    waitSeconds(1)
    closed = clickAndCountClosedDialogs(failedSaveOkButton, 2)
    print('CHECK dialogs closed by a second click there:', closed)
    closed = clickAndCountClosedDialogs(failedSavesOkButton, 2)
    print('CHECK dialogs closed by a click at OK of a dialog of two failed saves:', closed)
    print('CHECK paused by a dialog at the end:', isPausedByDialog())
end)

-- A message box reads # and the six characters after it as a colour
local nameWithHash = 'Balmora #2 #ff0000 red'

testing.registerMenuTest('save check: save with # in its name', function()
    menu.newGame({ bypass = true })
    coroutine.yield()
    menu.saveGame(nameWithHash)
    waitSeconds(1)
    print('CHECK ready for the screenshot')
    waitSeconds(2)
end)

testing.registerMenuTest('save check: failed save with # in its name', function()
    menu.loadGame('failing', 'start.omwsave')
    waitFrames(3)
    menu.saveGame(nameWithHash)
    waitSeconds(2)
    print('CHECK ready for the screenshot')
    waitSeconds(2)
end)

testing.registerMenuTest('save check: message with a path of usual length', function()
    menu.newGame({ bypass = true })
    coroutine.yield()
    -- The text of a failed background save, with a path as long as one in a home directory
    ui.showMessage("Failed to save game 'Quicksave': Failed to open "
        .. "'/home/user/.local/share/openmw/saves/Player/saving.tmp' for writing: No space left on device")
    waitSeconds(2)
    print('CHECK ready for the screenshot')
    waitSeconds(2)
end)

return {
    engineHandlers = {
        onFrame = testing.makeUpdateMenu(),
    },
    eventHandlers = testing.menuEventHandlers,
}
