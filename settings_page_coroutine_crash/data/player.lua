local ui = require('openmw.ui')

return {
    engineHandlers = {
        onInit = function()
            coroutine.wrap(function() ui.registerSettingsPage({ name = 'settings_page_coroutine_crash' }) end)()
        end,
    },
}
