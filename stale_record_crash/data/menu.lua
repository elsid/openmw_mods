local core = require('openmw.core')
local menu = require('openmw.menu')
local storage = require('openmw.storage')

local spellName = 'stale_record_crash spell'
local framesToRead = 10
local requested = false
local spell
local framesRead = 0

local function readName()
    return spell.name
end

return {
    engineHandlers = {
        onFrame = function()
            if spell then
                framesRead = framesRead + 1
                local ok, result = pcall(readName)
                if ok and result ~= spellName then
                    print(string.format('FAIL: the spell kept from the previous game has name %q, expected %q', result,
                        spellName))
                    menu.quit()
                    spell = nil
                elseif framesRead == framesToRead then
                    if ok then
                        print('OK: the spell kept from the previous game still has its name')
                    else
                        print(string.format('OK: reading the spell kept from the previous game failed with %q',
                            result))
                    end
                    menu.quit()
                    spell = nil
                end
            elseif menu.getState() == menu.STATE.NoGame then
                menu.newGame({ bypass = true })
            elseif not requested then
                core.sendGlobalEvent('StaleRecordCrashCreateSpell', spellName)
                requested = true
            else
                local id = storage.globalSection('StaleRecordCrash'):get('spellId')
                if id then
                    spell = core.magic.spells.records[id]
                    menu.newGame({ bypass = true })
                end
            end
        end,
    },
}
