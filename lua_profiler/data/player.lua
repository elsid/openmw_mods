local core = require('openmw.core')
local input = require('openmw.input')
local self = require('openmw.self')

local started = false
local count = 0

local function benchmark()
    if not started then
        input.setControlSwitch(input.CONTROL_SWITCH.Fighting, false)
        input.setControlSwitch(input.CONTROL_SWITCH.Jumping, false)
        input.setControlSwitch(input.CONTROL_SWITCH.Looking, false)
        input.setControlSwitch(input.CONTROL_SWITCH.Magic, false)
        input.setControlSwitch(input.CONTROL_SWITCH.VanityMode, false)
        input.setControlSwitch(input.CONTROL_SWITCH.ViewMode, false)
        started = true
    end
    if count < 2000 then
        count = count + 1
        self.type.stats.dynamic.health(self)
        return
    end
    core.quit()
end

return {
    engineHandlers = {
        onFrame = benchmark,
    },
}
