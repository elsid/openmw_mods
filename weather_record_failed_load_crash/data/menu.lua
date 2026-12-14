local core = require('openmw.core')
local menu = require('openmw.menu')

local secondsPerStep = 2
local description = 'weather record failed load crash'

local step = 'start'
local since = 0
local record

local function goTo(name)
    step = name
    since = core.getRealTime()
end

local function settled(state)
    return menu.getState() == state and core.getRealTime() - since > secondsPerStep
end

local function findSave()
    local dir = menu.getCurrentSaveDir()
    for slot, info in pairs(menu.getSaves(dir)) do
        if info.description == description then
            return dir, slot
        end
    end
    error('the save is not found')
end

return {
    engineHandlers = {
        onFrame = function()
            if step == 'start' then
                menu.newGame({ bypass = true })
                goTo('game')
            elseif step == 'game' and settled(menu.STATE.Running) then
                menu.saveGame(description)
                goTo('saved')
            elseif step == 'saved' and settled(menu.STATE.Running) then
                record = core.weather.records[1]
                print(string.format('CHECK: kept the weather record %s, loading a deleted save', tostring(record)))
                local dir, slot = findSave()
                -- The load runs on the next frame, after the file is gone, so it fails.
                menu.loadGame(dir, slot)
                menu.deleteGame(dir, slot)
                goTo('failed')
            elseif step == 'failed' and settled(menu.STATE.NoGame) then
                local ok, result = pcall(function() return string.format('%s %s', tostring(record), record.name) end)
                print(string.format('OK: the kept weather record after a failed load: %s %s', ok, result))
                menu.quit()
                step = 'done'
            end
        end,
    },
}
