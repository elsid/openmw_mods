local core = require('openmw.core')
local self = require('openmw.self')
local types = require('openmw.types')

local frame = 0
local spell

local function findSpell()
    for _, record in ipairs(core.magic.spells.records) do
        if record.type == core.magic.SPELL_TYPE.Spell then
            return record.id
        end
    end
end

return {
    engineHandlers = {
        onUpdate = function()
            frame = frame + 1
            if frame == 1 then
                spell = findSpell()
                types.Actor.spells(self):add(spell)
            elseif frame == 5 then
                types.Actor.setSelectedSpell(self, spell)
            elseif frame == 10 then
                print(string.format('CHECK: selected %s, removing it', types.Actor.getSelectedSpell(self)))
                types.Actor.spells(self):remove(spell)
            elseif frame == 15 then
                local selected = types.Actor.getSelectedSpell(self)
                if selected == nil then
                    print(string.format('OK: the removed spell %s is not selected', spell))
                else
                    print(string.format('FAIL: the removed spell %s is still selected: %s', spell, selected))
                end
                types.Player.sendMenuEvent(self, 'SpellRemoveSelectedDone')
            end
        end,
    },
}
