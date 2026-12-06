-- Menu script of save_thumbnail_check: drives the check once the game runs.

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

-- With the world paused and the HUD hidden every frame shows the same scene, so the screenshot has the frame the save
-- scales into its thumbnail. The screenshot is written asynchronously and quitting right after it discards the file.
local check = coroutine.create(function()
    while menu.getState() ~= menu.STATE.Running do
        coroutine.yield()
    end
    ui._setHudVisibility(false)
    core.sendGlobalEvent('saveThumbnailCheckTeleport')
    waitSeconds(1)
    waitFrames(10)
    core.sendGlobalEvent('saveThumbnailCheckPause')
    waitFrames(5)
    core.sendGlobalEvent('saveThumbnailCheckScreenshot')
    waitFrames(5)
    menu.saveGame('thumbnail')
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
