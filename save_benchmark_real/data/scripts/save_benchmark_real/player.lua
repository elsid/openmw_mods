local core = require('openmw.core')
local self = require('openmw.self')
local types = require('openmw.types')

-- Input reaching the window must not move the player or the camera, and neither may vanity mode.
local function disableControls()
    for _, key in ipairs({ 'Controls', 'Fighting', 'Jumping', 'Looking', 'Magic', 'ViewMode', 'VanityMode' }) do
        types.Player.setControlSwitch(self, types.Player.CONTROL_SWITCH[key], false)
    end
end

return {
    engineHandlers = {
        onInit = disableControls,
        onLoad = disableControls,
        onSave = function()
            print(string.format('SAVE_BENCHMARK phase=player t=%.6f', core.getRealTime()))
        end,
    },
}
