-- Menu script of first_person_depth_clear_check: drives the check once the game runs.

local core = require('openmw.core')
local menu = require('openmw.menu')
local ui = require('openmw.ui')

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

-- The fists need the time of the ready animation to come into view. The screenshot is written asynchronously and
-- quitting right after it discards the file.
local check = coroutine.create(function()
    while menu.getState() ~= menu.STATE.Running do
        coroutine.yield()
    end
    ui._setHudVisibility(false)
    waitSeconds(1)
    core.sendGlobalEvent('firstPersonDepthClearCheckReady')
    waitSeconds(2)
    core.sendGlobalEvent('firstPersonDepthClearCheckPause')
    waitFrames(5)
    core.sendGlobalEvent('firstPersonDepthClearCheckScreenshot')
    waitSeconds(2)
    print('CHECK done')
    menu.quit()
end)

return {
    engineHandlers = {
        onFrame = function()
            if coroutine.status(check) ~= 'dead' then
                local ok, message = coroutine.resume(check)
                if not ok then
                    error(message)
                end
            end
        end,
    },
}
