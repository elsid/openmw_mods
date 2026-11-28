local input = require('openmw.input')
local self = require('openmw.self')
local core = require('openmw.core')
local types = require('openmw.types')

input.setControlSwitch(input.CONTROL_SWITCH.Controls, false)
input.setControlSwitch(input.CONTROL_SWITCH.Fighting, false)
input.setControlSwitch(input.CONTROL_SWITCH.Jumping, false)
input.setControlSwitch(input.CONTROL_SWITCH.Looking, false)
input.setControlSwitch(input.CONTROL_SWITCH.Magic, false)
input.setControlSwitch(input.CONTROL_SWITCH.VanityMode, false)
input.setControlSwitch(input.CONTROL_SWITCH.ViewMode, false)

local nextTime = 0
local value = 0

return {
    engineHandlers = {
        onFrame = function()
            local time = core.getSimulationTime()
            if nextTime < time then
                if value == 0 then
                    value = 1
                else
                    value = 0
                end
                nextTime = time + 1
            end
            types.Actor.setStance(self, types.Actor.STANCE.Weapon)
            self.controls.use = value
        end,
    },
}
