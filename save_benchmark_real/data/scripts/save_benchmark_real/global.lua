local core = require('openmw.core')

return {
    engineHandlers = {
        onSave = function()
            print(string.format('SAVE_BENCHMARK phase=global t=%.6f', core.getRealTime()))
        end,
    },
}
