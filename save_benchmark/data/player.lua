local core = require('openmw.core')
local self = require('openmw.self')
local testing = require('testing_util')
local types = require('openmw.types')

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
        onSave = function()
            print(string.format('SAVE_BENCHMARK phase=player t=%.6f', core.getRealTime()))
        end,
    },
    eventHandlers = eventHandlers,
}
