local core = require('openmw.core')
local menu = require('openmw.menu')

-- Frames after the scale is set; the hang starts within the first few.
local framesToRun = 100

local started = false
local frames

return {
    engineHandlers = {
        onFrame = function()
            if not started then
                menu.newGame({ bypass = true })
                started = true
            elseif frames ~= nil then
                frames = frames + 1
                if frames == framesToRun then
                    print(string.format('OK: the game ran %d frames with the simulation time scale %g', frames,
                        core.getSimulationTimeScale()))
                    menu.quit()
                end
            end
        end,
    },
    eventHandlers = {
        SimulationTimeScaleHangSet = function()
            frames = 0
        end,
    },
}
