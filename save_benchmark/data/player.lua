local core = require('openmw.core')
local self = require('openmw.self')
local testing = require('testing_util')
local types = require('openmw.types')

-- Nothing may move the player or the camera during the measured saves: neither input reaching the window nor vanity
-- mode, which the camera script starts after fVanityDelay seconds of idling and which orbits the camera.
local function disableControls()
    for _, key in ipairs({ 'Controls', 'Fighting', 'Jumping', 'Looking', 'Magic', 'ViewMode', 'VanityMode' }) do
        types.Player.setControlSwitch(self, types.Player.CONTROL_SWITCH[key], false)
    end
end

local eventHandlers = {
    SaveBenchmarkSelectSpell = function(spellId)
        types.Actor.setSelectedSpell(self, spellId)
    end,
}
for name, handler in pairs(testing.localEventHandlers) do
    eventHandlers[name] = handler
end

return {
    engineHandlers = {
        onFrame = testing.updateLocal,
        onInit = disableControls,
        onLoad = disableControls,
        onSave = function()
            print(string.format('SAVE_BENCHMARK phase=player t=%.6f', core.getRealTime()))
        end,
    },
    eventHandlers = eventHandlers,
}
