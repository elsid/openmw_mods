local core = require('openmw.core')
local storage = require('openmw.storage')
local world = require('openmw.world')

return {
    eventHandlers = {
        StaleRecordCrashCreateSpell = function(name)
            local spell = world.createRecord(core.magic.spells.createRecordDraft({ name = name, cost = 1 }))
            storage.globalSection('StaleRecordCrash'):set('spellId', spell.id)
        end,
    },
}
