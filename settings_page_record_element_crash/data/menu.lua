local core = require('openmw.core')
local ui = require('openmw.ui')

local done = false

return {
    engineHandlers = {
        onFrame = function()
            if done then
                return
            end
            done = true
            ui.registerSettingsPage({
                key = 'settings_page_record_element_crash',
                l10n = 'Interface',
                name = 'RecordAsElement',
                element = core.magic.effects.records.fortifyhealth,
            })
            print('CHECK: registered a settings page with a magic effect record as element, open Options to read it')
        end,
    },
}
